#!/bin/sh
set -eu
[ $# = 2 ] && printf '%s\n' "$2" | grep -Eqx '[0-9a-f]{40}' || {
	echo 'usage: scripts/require-ci.sh OWNER/REPOSITORY FULL-COMMIT' >&2
	exit 2
}
repository=$1
commit=$2
wait_for_start=300
wait_for_end=3600
between=20
waited=0

fail() {
	echo "::error title=CI hasn't passed::$1"
	exit 1
}

while :; do
	run=$(gh api "repos/$repository/actions/workflows/ci.yml/runs?event=push&branch=main&head_sha=$commit&per_page=1" \
		--jq '.workflow_runs[0] | select(. != null) | [.status, (.conclusion // "none"), .html_url] | join(" ")')
	status=${run%% *}
	rest=${run#* }
	conclusion=${rest%% *}
	link=${rest#* }
	case $status in
	'')
		[ "$waited" -lt "$wait_for_start" ] || fail "CI has no run for the push of $commit to main. Tag a commit that was pushed to main and that CI ran on."
		echo "CI has no run for $commit yet; waiting."
		;;
	completed)
		[ "$conclusion" = success ] || fail "CI ended as $conclusion on $commit: $link. Re-run its failed jobs if the commit wasn't the cause, then re-run this job. Otherwise release a commit that CI passes on."
		echo "CI passed on $commit: $link"
		exit 0
		;;
	*)
		[ "$waited" -lt "$wait_for_end" ] || fail "CI is still $status on $commit after $((wait_for_end / 60)) minutes: $link. Re-run this job when it has ended."
		echo "CI is $status on $commit; waiting."
		;;
	esac
	sleep "$between"
	waited=$((waited + between))
done
