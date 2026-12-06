#!/bin/sh
cd "$(dirname -- "$0")/.." || exit 1
problems=$(
	grep -nE '<script>|<script [^>]*>[^<]|<style|[[:space:]]style=|[[:space:]]on[a-z]+=' index.html | sed 's|^|index.html:|; s|$|: inline script, style or handler, which the page'"'"'s CSP refuses|'
	for f in *.ts components/*.ts lib/*.ts; do
		grep -nE 'innerHTML|outerHTML|insertAdjacentHTML|document\.write|\beval\(|new Function\(' "$f" | sed "s|^|$f:|; s|$|: HTML or code built from strings|"
	done
)
if [ -n "$problems" ]; then
	printf '%s\n' "$problems"
	exit 1
fi
echo "Page: no inline script, style or handler in index.html, and no HTML or code built from strings."
