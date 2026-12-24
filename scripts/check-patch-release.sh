#!/bin/sh
set -eu
[ $# = 2 ] && printf '%s\n' "$2" | grep -Eqx 'v[0-9]+\.[0-9]+\.[0-9]+' || {
	echo 'usage: scripts/check-patch-release.sh OWNER/REPOSITORY vMAJOR.MINOR.PATCH, in a clone with the whole history and its tags' >&2
	exit 2
}
repository=$1
tag=$2
series=${tag%.*}

[ "${tag##*.}" != 0 ] || {
	echo "$tag starts the series $series, which may hold breaking changes."
	exit 0
}

work=$(mktemp -d "${TMPDIR:-/tmp}/check-patch-release.XXXXXX")
trap 'rm -rf "$work"' EXIT
trap 'exit 1' HUP INT TERM

git tag --list "$series.*" --merged "$tag" --sort=-version:refname >"$work/tags"
previous=$(awk -v tag="$tag" '$0 != tag && /^v[0-9]+\.[0-9]+\.[0-9]+$/ { print; exit }' "$work/tags")
[ -n "$previous" ] || {
	echo "::error title=No earlier release::$tag is a patch release, but the history before it holds no release of the series $series. A series starts with $series.0."
	exit 1
}

git rev-list --first-parent "$previous..$tag" >"$work/commits"
: >"$work/refused"
while read -r commit; do
	gh api --paginate "repos/$repository/commits/$commit/pulls" >"$work/pulls"
	jq -rs --arg commit "$commit" '
		[add // [] | .[] | select(.merge_commit_sha == $commit)] | first
		| if . == null then "refused commit \($commit) came from no pull request"
		else
			([.labels[].name | select(. == "breaking" or . == "not-breaking")] | sort) as $given
			| if $given == ["not-breaking"] then "fine #\(.number) is labelled not-breaking"
			elif $given == [] and .user.login == "dependabot[bot]" then "fine #\(.number) is Dependabot'\''s, and has no label"
			elif $given == [] then "refused #\(.number) is labelled neither breaking nor not-breaking"
			else "refused #\(.number) is labelled \($given | join(" and "))"
			end
		end' "$work/pulls" >"$work/verdict"
	sed -n 's/^fine //p' "$work/verdict"
	sed -n 's/^refused //p' "$work/verdict" >>"$work/refused"
done <"$work/commits"

[ -s "$work/refused" ] || {
	echo "$tag holds no breaking change since $previous."
	exit 0
}
sed 's/^/::error title=Not a patch release::/' "$work/refused"
echo "$tag is a patch release, so every pull request in it since $previous must count as not-breaking. Correct a wrong or missing label and re-run this job, or delete the tag and start a new series."
exit 1
