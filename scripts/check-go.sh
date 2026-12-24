#!/bin/sh
cd "$(dirname -- "$0")/nocomments" || exit 2
govulncheck_version=v1.9.0
failed=
export GOWORK=off GOFLAGS=-mod=readonly

run() {
	echo "check-go: $*"
	"$@" || failed="$failed, $*"
}

unchecked() {
	root=$(git rev-parse --show-toplevel) || return 1
	checked=$(go list -f '{{range .GoFiles}}{{$.Dir}}/{{.}}{{"\n"}}{{end}}' ./...) || return 1
	tracked=$(git -C "$root" -c core.quotePath=false ls-files --cached --others --exclude-standard -- '*.go') || return 1
	missed=$(printf '%s\n' "$tracked" | while IFS= read -r file; do
		printf '%s\n' "$checked" | grep -Fxq "$root/$file" || printf '%s\n' "$file"
	done)
	[ -z "$missed" ] && return 0
	printf '%s\n' "$missed"
	echo "check-go: Go leaves these files out of ./..., so nothing checks them. Move them into a package of scripts/nocomments, or delete them"
	return 1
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
	run unchecked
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
