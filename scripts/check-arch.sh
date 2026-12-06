#!/bin/sh
cd "$(dirname -- "$0")/.." || exit 1
min_modules=80
min_imports=250
root=$(pwd)
out=$(mktemp -d "${TMPDIR:-/tmp}/page-arch.XXXXXX") || exit 1
trap 'rm -rf "$out"' EXIT
node_modules/.bin/tsc -p tsconfig.json --outDir "$out" || exit 1
report=$(cd "$out" && "$root/node_modules/.bin/depcruise" --config "$root/.dependency-cruiser.json" --output-type err . 2>&1)
rc=$?
printf '%s\n' "$report"
if [ "$rc" -ne 0 ]; then
	echo 'check-arch: failed; the rules are in .dependency-cruiser.json'
	exit 1
fi
counts=$(printf '%s\n' "$report" | sed -n 's/.*(\([0-9][0-9]*\) modules, \([0-9][0-9]*\) dependencies cruised)$/\1 \2/p')
set -- $counts
if [ "${1:-0}" -lt "$min_modules" ] || [ "${2:-0}" -lt "$min_imports" ]; then
	echo "check-arch: found ${1:-no} modules and ${2:-no} imports, below the floor of $min_modules modules and $min_imports imports; the check is effectively off, refusing to pass"
	exit 1
fi
