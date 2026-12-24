#!/bin/sh
page=http://127.0.0.1:7790
served=$(mktemp "${TMPDIR:-/tmp}/served.XXXXXX") || exit 2
trap 'rm -f "$served"' EXIT

waited=0
until curl -fsS --max-time 5 -o "$served" "$page/" 2>/dev/null; do
	waited=$((waited + 1))
	[ "$waited" -lt 60 ] || {
		echo "check-served: nothing served the page at $page within $waited tries, one second apart"
		exit 1
	}
	sleep 1
done
failed=
grep -q 'type="module"' "$served" || {
	echo "check-served: $page/ isn't the page: it has no module script"
	failed=1
}

expect() {
	want=$1 what=$2
	shift 2
	got=$(curl -s --max-time 10 -o /dev/null -w '%{http_code}' "$@")
	[ "$got" = "$want" ] && return
	echo "check-served: $what answered $got, not $want"
	failed=1
}

expect 200 'the guide' -X POST -H "Origin: $page" -H 'Content-Type: application/json' -d '{}' "$page/api/docs"
expect 200 'saving a theme' -X POST -H "Origin: $page" -H 'Content-Type: application/json' -d '{"theme":"dracula"}' "$page/api/prefs"
expect 421 'a request for another host' -H 'Host: example.com' "$page/"
expect 403 'a request from another site' -H 'Sec-Fetch-Site: cross-site' "$page/"
[ -z "$failed" ] || exit 1
echo "check-served: $page serves the page and its guide, saves a theme, and refuses another host and another site"
