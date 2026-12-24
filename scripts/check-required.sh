#!/bin/sh
cd "$(dirname -- "$0")/.." || exit 2
ruleset=.github/rulesets/main.json
[ $# = 1 ] || {
	echo 'usage: scripts/check-required.sh WORKFLOWS, a file with a {"file", "workflow"} object for each workflow, as scripts/lint.sh required-checks writes it' >&2
	exit 2
}
problems=$(jq -rn --arg ruleset "$ruleset" --slurpfile workflows "$1" --slurpfile rules "$ruleset" '
def list: if . == null then [] else [.] | flatten end;
def triggers: .workflow.on
	| if type == "object" then . else list | map({key: ., value: null}) | from_entries end
	| [to_entries[] | select(.key == "pull_request" or .key == "pull_request_target") | .value // {}];
def leaves_out($filter):
	(.[$filter] | list) as $values
	| if $filter == "types" then ["opened", "reopened", "synchronize"] - $values != []
	  elif $filter == "branches" then $values - ["main", "*", "**"] == $values or any($values[]; startswith("!"))
	  else true end;
def filters: [.[] as $trigger | ("paths", "paths-ignore", "branches", "branches-ignore", "types") as $filter
	| select($trigger | has($filter) and leaves_out($filter)) | $filter] | unique;
def unknown: if .job.uses then "a reusable workflow"
	elif .job.strategy then "a strategy"
	elif .name | contains("${{") then "an expression in its name"
	else null end;
def skippable: .job | has("if") and (.if | tostring | gsub("\\$\\{\\{|\\}\\}|\\s"; "")) != "always()";
[$rules[0].rules[] | select(.type == "required_status_checks") | .parameters.required_status_checks[].context] as $required
| [$workflows[] | .file as $file | triggers as $triggers | select($triggers != []) | ($triggers | filters) as $filters
	| .workflow.jobs | to_entries[]
	| {file: $file, filters: $filters, job: .value, name: (.value.name // .key | tostring)}] as $jobs
| ($jobs | map(select(unknown == null))) as $known
| (range($jobs | length) as $i | $jobs[$i]
	| .name as $name | "\(.file): \"\($name)\"" as $job
	| (if unknown then
		"\($job) has \(unknown), so its check\u0027s name can\u0027t be known. Write one job for each check."
	  else
		(select($required | index([$name]) | not)
			| "\($job) runs on pull requests but isn\u0027t required, so a pull request can merge while it fails. Add it to \($ruleset)."),
		([$jobs[:$i][] | select(unknown == null and .name == $name)] | select(length > 0)
			| "\($job) has the same name as a job in \(.[0].file), so one could pass for the other. Give each its own name.")
	  end),
	  (select(skippable)
		| "\($job) can be skipped by its if, and GitHub counts a skipped check as passed. Remove the if."),
	  (.filters[]
		| "\($job) doesn\u0027t run on every pull request, because of its workflow\u0027s \(.) filter, and one without it would wait for it forever. Remove the filter.")),
  (($required - [$known[].name])[]
	| "\($ruleset): \"\(.)\" is required, but no job that runs on pull requests has that name, so every pull request would wait for it forever.")
') && count=$(jq '[.rules[] | select(.type == "required_status_checks") | .parameters.required_status_checks[]] | length' "$ruleset") || {
	echo "check-required: couldn't read the workflows or $ruleset"
	exit 2
}
if [ -n "$problems" ]; then
	printf '%s\n' "$problems"
	echo "Required checks: $(printf '%s\n' "$problems" | wc -l | tr -d ' ') problem(s)."
	exit 1
fi
echo "Required checks: the $count checks that pull requests report and the ones $ruleset requires agree."
