#!/bin/sh
cd "$(dirname -- "$0")/.." || exit 2
list=$(mktemp "${TMPDIR:-/tmp}/tree-state.XXXXXX") || exit 2
trap 'rm -f "$list"' EXIT
git rev-parse HEAD || exit 2
git status --porcelain --untracked-files=all || exit 2
sh scripts/files.sh >"$list" || exit 2
xargs -0 cksum <"$list"
