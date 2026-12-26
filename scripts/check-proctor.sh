#!/bin/sh
cd "$(dirname -- "$0")/.." || exit 2

stop() {
	echo "check-proctor: $1" >&2
	exit "${2:-1}"
}

series=$(sed -n 's/^  proctor: "\([0-9][0-9]*\.[0-9][0-9]*\)"$/\1/p' proctor/proctor.yaml)
[ -n "$series" ] || stop "proctor/proctor.yaml's requires.proctor names no series, such as \"0.28\""
case ${1:-} in
series)
	echo "series=$series"
	exit 0
	;;
run) image=${2:?usage: scripts/check-proctor.sh run IMAGE} ;;
rehearse) image=software-factory-client:rehearsal ;;
*)
	echo 'usage: scripts/check-proctor.sh series|run IMAGE|rehearse' >&2
	exit 2
	;;
esac
command -v proctor >/dev/null || stop "Proctor $series isn't installed" 3
found=$(proctor version) || stop "proctor version failed"
case $found in
"$series".*) ;;
*) stop "Proctor $series isn't installed; the proctor on PATH is $found" 3 ;;
esac
if [ "$1" = rehearse ]; then
	[ -z "$(git status --porcelain)" ] || stop "the checkout has uncommitted changes, and the pipeline tests a commit; commit or stash them first"
	git fetch --quiet origin main || stop "couldn't fetch origin/main, the commit the pipeline compares with"
	docker build --target runtime --tag "$image" . || stop "the image didn't build"
fi
digest=$(docker image inspect --format '{{.Id}}' "$image") || stop "there is no image $image to run the specifications against"
if [ "$1" = rehearse ]; then
	report=$(mktemp "${TMPDIR:-/tmp}/proctor-rehearsal.XXXXXX") || exit 2
	echo "check-proctor: rehearsing the commit as if the owner had approved its changes to protected files; the report is $report"
	APP_IMAGE=$image APP_BUILT_DIGEST=$digest proctor run --authoritative --rehearse --config proctor/proctor.yaml --no-progress \
		--base origin/main --approved-head "$(git rev-parse HEAD)" \
		--environment-var APP_IMAGE --environment-var APP_BUILT_DIGEST --report "$report" || stop "the rehearsal of the pipeline's run failed"
	exit 0
fi
proctor validate --config proctor/proctor.yaml || stop "proctor validate failed"
APP_IMAGE=$image APP_BUILT_DIGEST=$digest proctor run --config proctor/proctor.yaml --no-progress || stop "proctor run failed against $image"
