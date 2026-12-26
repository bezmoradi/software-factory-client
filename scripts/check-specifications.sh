#!/bin/sh
cd "$(dirname -- "$0")/.." || exit 2
[ $# = 1 ] || {
	echo 'usage: scripts/check-specifications.sh SPECIFICATIONS, a file with a {"file", "specification"} object for each specification, as scripts/lint.sh specifications writes it' >&2
	exit 2
}
problems=$(jq -rn --slurpfile files "$1" '
def reads: .do | endswith(".received") or endswith(".page");
def nothing_happened: (.expect // {}) as $e
	| ($e | has("none"))
	  or (($e.equal // {}) | to_entries | any((.key | test("\\.(count|visible)$|_errors$|_requests$")) and (.value == 0 or .value == false or .value == [])))
	  or (($e.length // {}) | any(. == 0));
def acts_on_page: .do | endswith(".click") or endswith(".fill");
def waits_until_connected: .eventually and ((.expect.present // []) | any(endswith(".attributes.hidden")))
	and ((.with.selectors // {}) | any(. == "#state"));
$files[] | .file as $file | (.specification.scenarios // []) + (.specification.tables // []) | .[]
| .id as $id | (.steps // [.]) as $steps
| range($steps | length) as $i | $steps[$i]
| "\($file): \($id) \(.id // "")" as $where
| (select(reads and nothing_happened and (.consistently or .never or .eventually | not))
	| "\($where): it looks once for something that must not be there, and passes when it only hasn\u0027t come yet. Wait for a sign that the moment has passed, then use consistently."),
  (select(reads and .eventually and (.expect | has("none")))
	| "\($where): eventually takes the first look at which nothing is there yet. Put the none claim in a step of its own with consistently."),
  (select(acts_on_page and .on)
	| .on as $page
	| select([$steps[:$i][] | select(.on == $page and waits_until_connected)] == [])
	| "\($where): it acts on the page before a step has waited until the page is connected. Add the ready step PAGE-004 has before it.")
') || exit 2
if [ -n "$problems" ]; then
	printf '%s\n' "$problems"
	exit 1
fi
echo "Specifications: no step acts on a page that may not be connected, and none looks only once for something that must not happen."
