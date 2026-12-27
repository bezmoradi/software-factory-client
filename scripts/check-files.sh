#!/bin/sh
cd "$(dirname -- "$0")/.." || exit 1
limit=524288
tmp=$(mktemp -d "${TMPDIR:-/tmp}/check-files.XXXXXX") || exit 1
trap 'rm -rf "$tmp"' EXIT

sh scripts/files.sh >"$tmp/z" || exit 1
tr '\n\0' '?\n' <"$tmp/z" >"$tmp/list"

while IFS= read -r f; do
	[ -f "$f" ] || continue
	size=$(wc -c <"$f" | tr -d ' ')
	[ "$size" -gt "$limit" ] && printf '%s: %s bytes, over 512 KiB\n' "$f" "$size"
	grep -Iq . "$f" 2>/dev/null || continue
	grep -Il "$(printf '\r')" "$f" >/dev/null 2>&1 && printf '%s: CRLF line endings\n' "$f"
	grep -InE '^(<<<<<<< |>>>>>>> |=======$)' "$f" 2>/dev/null | sed "s|^|$f:|; s|$|: a merge conflict marker|"
done <"$tmp/list" >"$tmp/problems"

LC_ALL=C grep -E '^-|[^A-Za-z0-9._/-]' "$tmp/list" | sed 's|$|: a path may hold only letters, digits, dots, hyphens, underscores and slashes, and may not start with a hyphen, because a tool can read such a name as an option|' >>"$tmp/problems"

grep -E '(^|/)(\.npmrc|npm-shrinkwrap\.json)$' "$tmp/list" | sed 's|$|: npm reads it before the settings and the lockfile the checks rely on, so it could switch them off|' >>"$tmp/problems"

grep -E '(^|/)CLAUDE\.md$|^\.claude/' "$tmp/list" | sed 's|$|: instructions for one coding agent only; write them in an AGENTS.md or in docs/agents/, which every agent reads|' >>"$tmp/problems"

tr '[:upper:]' '[:lower:]' <"$tmp/list" | sort | uniq -d | sed 's|$|: two paths differ only by case|' >>"$tmp/problems"

grep -E '\.(ts|js|mjs|cjs)$' "$tmp/list" >"$tmp/code"
while IFS= read -r f; do
	grep -nE 'credentials\.json|find-generic-password|[Kk]eychain|setup-token|oauth/token' "$f" | sed "s|^|$f:|; s|$|: code that names a credential store, which no code reads|"
	grep -nE 'env(\.|\[.)[A-Z0-9_]*(API_?KEY|AUTH_TOKEN|OAUTH_TOKEN)' "$f" | sed "s|^|$f:|; s|$|: code that reads a model key variable|"
done <"$tmp/code" >>"$tmp/problems"

if [ -s "$tmp/problems" ]; then
	cat "$tmp/problems"
	exit 1
fi
echo "Files: none over 512 KiB, no CRLF, no conflict markers, no paths differing only by case or holding unusual characters, no .npmrc or npm-shrinkwrap.json, no instructions for one coding agent only, and no code naming a credential store or reading a model key."
