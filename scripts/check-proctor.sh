#!/bin/sh
cd "$(dirname -- "$0")/.." || exit 2

stop() {
	echo "check-proctor: $1" >&2
	exit "${2:-1}"
}

series=$(sed -n 's/^  proctor: "\([0-9][0-9]*\.[0-9][0-9]*\)"$/\1/p' proctor/proctor.yaml)
[ -n "$series" ] || stop "proctor/proctor.yaml's requires.proctor names no series, such as \"0.25\""
case ${1:-} in
series)
	echo "series=$series"
	exit 0
	;;
run) image=${2:?usage: scripts/check-proctor.sh run IMAGE} ;;
*)
	echo 'usage: scripts/check-proctor.sh series|run IMAGE' >&2
	exit 2
	;;
esac
command -v proctor >/dev/null || stop "Proctor $series isn't installed" 3
found=$(proctor version) || stop "proctor version failed"
case $found in
"$series".*) ;;
*) stop "Proctor $series isn't installed; the proctor on PATH is $found" 3 ;;
esac
digest=$(docker image inspect --format '{{.Id}}' "$image") || stop "there is no image $image to run the specifications against"
proctor validate --config proctor/proctor.yaml || stop "proctor validate failed"
APP_IMAGE=$image APP_BUILT_DIGEST=$digest proctor run --config proctor/proctor.yaml --no-progress || stop "proctor run failed against $image"
