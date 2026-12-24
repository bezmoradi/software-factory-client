#!/bin/sh
cd "$(dirname -- "$0")/.." || exit 2
usage='usage: scripts/check-image.sh build PLATFORMS [docker buildx build options]
       scripts/check-image.sh start linux/amd64|linux/arm64 IMAGE
       scripts/check-image.sh rehearse linux/amd64|linux/arm64 IMAGE'

stop() {
	echo "check-image: $1" >&2
	exit "${2:-1}"
}

build() {
	platforms=$1
	shift
	docker buildx build --platform "$platforms" --target runtime --no-cache --provenance=false --sbom=false "$@" .
}

machine_of() {
	docker run --rm --platform "$1" --entrypoint uname "$2" -m
}

runs_here() {
	base=$(sed -n '1s/^FROM \([^ ]*\) AS .*/\1/p' Dockerfile)
	[ -n "$base" ] || stop "Dockerfile's first line names no image"
	machine_of "$1" "$base" >/dev/null 2>&1 || stop "Docker can't run $1 images on this machine; it needs QEMU for that platform" 3
}

start() {
	platform=$1 image=$2
	case $platform in
	linux/amd64) want=x86_64 ;;
	linux/arm64) want=aarch64 ;;
	*) stop "no such platform here: $platform" 2 ;;
	esac
	got=$(machine_of "$platform" "$image") || stop "$image doesn't run on $platform"
	[ "$got" = "$want" ] || stop "$image runs as $got on $platform, not $want"
	container=$(docker run -d --platform "$platform" --read-only --tmpfs /tmp --volume /state \
		--cap-drop ALL --security-opt no-new-privileges:true -p 127.0.0.1:7790:7790 "$image") || {
		[ -z "$container" ] || docker rm -fv "$container" >/dev/null
		stop "$image didn't start on $platform"
	}
	trap 'docker rm -fv "$container" >/dev/null' EXIT
	trap 'exit 1' HUP INT TERM
	sh scripts/check-served.sh || {
		docker logs "$container"
		stop "$image doesn't serve the page as it must on $platform"
	}
	user=$(docker exec "$container" id -u) || stop "couldn't ask $image which user it runs as"
	[ "$user" = 1000 ] || stop "$image runs as user $user, not 1000"
	echo "check-image: $image serves the page on $platform as user $user"
}

action=${1:-}
[ $# -ge 2 ] || {
	echo "$usage" >&2
	exit 2
}
shift
case $action in
build) build "$@" ;;
start) start "$1" "${2:?$usage}" ;;
rehearse)
	platform=$1 image=${2:?$usage}
	runs_here "$platform"
	build "$platform" --load --tag "$image" || stop "the image didn't build for $platform"
	start "$platform" "$image"
	;;
*)
	echo "$usage" >&2
	exit 2
	;;
esac
