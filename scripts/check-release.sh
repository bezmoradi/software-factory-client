#!/bin/sh
cd "$(dirname -- "$0")/.." || exit 2
out=$(mktemp -d "${TMPDIR:-/tmp}/check-release.XXXXXX") || exit 2
trap 'rm -rf "$out"' EXIT
trap 'exit 1' HUP INT TERM

if said=$(sh scripts/install.sh 2>&1); then
	echo "check-release: scripts/install.sh ran as it is in the repository, where it's only a template"
	exit 1
fi
case $said in
*"the template in the repository"*) echo "check-release: the install template refuses to run" ;;
*)
	printf '%s\n' "$said"
	echo "check-release: scripts/install.sh failed for another reason than being a template"
	exit 1
	;;
esac
stand_in=sha256:$(printf '%064d' 0 | tr 0 a)
sh scripts/release-files.sh 0.0.0 ghcr.io/bezmoradi/software-factory-client "$stand_in" "$out"
