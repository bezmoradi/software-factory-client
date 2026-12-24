#!/bin/sh
cd "$(dirname -- "$0")/.." || exit 2

stop() {
	echo "check-node: $1" >&2
	exit "${2:-1}"
}

read_versions() {
	from=$(sed -n 's/^FROM docker\.io\/library\/node:\([^ ]*\) AS .*/\1/p' Dockerfile)
	[ "$(printf '%s\n' "$from" | wc -l | tr -d ' ')" = 2 ] || stop "Dockerfile doesn't have two FROM lines that name docker.io/library/node"
	[ "$(printf '%s\n' "$from" | sort -u | wc -l | tr -d ' ')" = 1 ] || stop "Dockerfile's two FROM lines name different Node.js images: $(printf '%s' "$from" | tr '\n' ' ')"
	shipped=$(printf '%s\n' "$from" | sed -n '1s/^\([0-9][0-9]*\.[0-9][0-9]*\.[0-9][0-9]*\)-.*/\1/p')
	[ -n "$shipped" ] || stop "Dockerfile's FROM lines name no exact Node.js version"
	oldest=$(sed -n 's/^    "node": "^\([0-9][0-9]*\.[0-9][0-9]*\) .*/\1.0/p' package.json)
	[ -n "$oldest" ] || stop "package.json's engines.node doesn't start with the oldest version, such as ^22.18"
}

find_node() {
	IFS=:
	for dir in $PATH "${NVM_DIR:-$HOME/.nvm}/versions/node/v$1/bin"; do
		if [ -x "$dir/node" ] && [ -x "$dir/npm" ] && [ "$("$dir/node" --version 2>/dev/null)" = "v$1" ]; then
			unset IFS
			PATH=$dir:$PATH
			export PATH
			return 0
		fi
	done
	unset IFS
	return 1
}

serve_and_ask() {
	state=$(mktemp -d "${TMPDIR:-/tmp}/check-node.XXXXXX") || return 1
	SF_ENGINE_URL=http://127.0.0.1:7799 SF_CLIENT_OPEN=0 SF_CLIENT_STATE=$state node server/start.ts >"$state/log" 2>&1 &
	server=$!
	trap 'kill "$server" 2>/dev/null; rm -rf "$state"' EXIT
	trap 'exit 1' HUP INT TERM
	sh scripts/check-served.sh
	answered=$?
	if ! kill -0 "$server" 2>/dev/null; then
		echo "check-node: the server this check started isn't running, so another program may have answered on its port"
		answered=1
	fi
	[ "$answered" = 0 ] || cat "$state/log"
	kill "$server" 2>/dev/null
	wait "$server" 2>/dev/null
	return "$answered"
}

code() {
	node_modules/.bin/tsc -p tsconfig.json --noEmit &&
		node_modules/.bin/tsc -p server/tsconfig.json &&
		sh scripts/check-forms.sh &&
		sh scripts/check-page.sh
}

build() {
	rm -rf dist &&
		node_modules/.bin/tsc -p tsconfig.json &&
		mkdir -p dist/styles &&
		cp index.html icon.svg dist/ &&
		cp styles/*.css dist/styles/ &&
		cp docs.md dist/docs.md
}

run() {
	echo "check-node: $* on Node.js $version"
	"$@" || failed="$failed, $*"
}

check_on() {
	version=$1
	find_node "$version" || stop "Node.js $version isn't installed; add its folder to PATH, or install it with nvm" 3
	failed=
	run npm ci --ignore-scripts --no-audit --no-fund
	[ -z "$failed" ] && run code
	[ -z "$failed" ] && run build
	[ -z "$failed" ] && run serve_and_ask
	[ -z "$failed" ] || stop "failed on Node.js $version: ${failed#, }"
	echo "check-node: passed on Node.js $(node --version)"
}

case ${1:-} in
versions)
	read_versions
	echo "shipped=$shipped"
	echo "oldest=$oldest"
	;;
shipped)
	read_versions
	check_on "$shipped"
	;;
oldest)
	read_versions
	check_on "$oldest"
	;;
code) code ;;
build) build ;;
vulnerabilities) npm audit --package-lock-only ;;
*)
	echo 'usage: scripts/check-node.sh versions|shipped|oldest|code|build|vulnerabilities' >&2
	exit 2
	;;
esac
