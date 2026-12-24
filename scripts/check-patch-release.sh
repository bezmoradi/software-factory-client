#!/bin/sh
set -eu
[ $# = 2 ] && printf '%s\n' "$2" | grep -Eqx 'v(0|[1-9][0-9]*)(\.(0|[1-9][0-9]*)){2}' || {
	echo 'usage: scripts/check-patch-release.sh OWNER/REPOSITORY vMAJOR.MINOR.PATCH, with no leading zero in a number, in a clone with the whole history and its tags' >&2
	exit 2
}
repository=$1
tag=$2
series=${tag%.*}

[ "${tag##*.}" != 0 ] || {
	echo "$tag starts the series $series, which may hold breaking changes."
	exit 0
}

first=$series.0
git rev-parse --quiet --verify "refs/tags/$first^{commit}" >/dev/null || {
	echo "::error title=No first release::$tag is a patch release, but there is no tag $first to compare it with. A series starts with $first."
	exit 1
}
git merge-base --is-ancestor "refs/tags/$first^{commit}" "refs/tags/$tag^{commit}" || {
	echo "::error title=Not after the first release::$tag doesn't follow $first, so what changed between them is unknown. Tag a commit on main that comes after $first."
	exit 1
}

work=$(mktemp -d "${TMPDIR:-/tmp}/check-patch-release.XXXXXX")
trap 'rm -rf "$work"' EXIT
trap 'exit 1' HUP INT TERM

git rev-list --first-parent "refs/tags/$first..refs/tags/$tag" >"$work/commits"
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
	echo "$tag holds no breaking change since $first."
	exit 0
}
sed 's/^/::error title=Not a patch release::/' "$work/refused"
echo "$tag is a patch release, so every pull request in it since $first must count as not-breaking. Correct a wrong or missing label and re-run this job, or delete the tag and start a new series."
exit 1
