#!/bin/sh
cd "$(dirname -- "$0")/nocomments" || exit 2
govulncheck_version=v1.9.0
failed=
export GOWORK=off

run() {
	echo "check-go: $*"
	"$@" || failed="$failed, $*"
}

unformatted() {
	files=$(gofmt -l .) || return 1
	[ -z "$files" ] && return 0
	printf '%s\n' "$files"
	echo "check-go: run gofmt -w on these files"
	return 1
}

outdated() {
	changes=$(go fix -diff ./...) || return 1
	[ -z "$changes" ] && return 0
	printf '%s\n' "$changes"
	echo "check-go: go fix would make these changes; run go fix ./... in scripts/nocomments"
	return 1
}

case ${1:-} in
modules)
	run go build -o /dev/null ./...
	run go vet ./...
	run go mod tidy -diff
	run unformatted
	run outdated
	;;
vulnerabilities) run go run "golang.org/x/vuln/cmd/govulncheck@$govulncheck_version" ./... ;;
*)
	echo 'usage: scripts/check-go.sh modules|vulnerabilities' >&2
	exit 2
	;;
esac
[ -z "$failed" ] || {
	echo "check-go: failed in scripts/nocomments: ${failed#, }"
	exit 1
}
