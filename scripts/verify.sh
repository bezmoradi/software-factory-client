#!/bin/sh
cd "$(dirname -- "$0")/.." || exit 2
[ $# = 0 ] || {
	echo 'usage: scripts/verify.sh' >&2
	exit 2
}
cannot_run=3
commit=$(git rev-parse HEAD) || exit 2
changes=$(git status --porcelain --untracked-files=all) || exit 2
work=$(mktemp -d "${TMPDIR:-/tmp}/verify.XXXXXX") || exit 2
: >"$work/results"
sh scripts/tree-state.sh >"$work/before" || exit 2
amd64_image=software-factory-client:verify-amd64
arm64_image=software-factory-client:verify-arm64
passed=0
failed=0
not_run=0

clean_up() {
	docker image rm "$amd64_image" "$arm64_image" >/dev/null 2>&1
	rm -rf "$work"
}
trap clean_up EXIT
trap 'echo "verify: interrupted"; exit 1' HUP INT TERM

without() {
	for tool in "$@"; do
		command -v "$tool" >/dev/null 2>&1 || {
			echo "$tool isn't installed"
			return
		}
	done
}

docker=
docker info >/dev/null 2>&1 || docker="Docker isn't running"
go=$(without go)
node=$(without node npm)
served=
curl -s --max-time 5 -o /dev/null http://127.0.0.1:7790/ && served="another program already answers at 127.0.0.1:7790"
commits=
description=$commit
[ -z "$changes" ] || {
	commits="the checkout has uncommitted changes, and this check reads commits"
	description="$commit, with uncommitted changes"
}

result() {
	printf '%-8s %s\n' "$1" "$2" | tee -a "$work/results"
}

skip() {
	not_run=$((not_run + 1))
	result 'NOT RUN' "$1: $2. Repeat: $3"
}

check() {
	name=$1 missing=$2 command=$3
	[ -z "$missing" ] || {
		skip "$name" "$missing" "$command"
		return 1
	}
	began=$(date +%s)
	sh -c "$command" >"$work/output" 2>&1 </dev/null
	code=$?
	seconds=$(($(date +%s) - began))
	case $code in
	0)
		passed=$((passed + 1))
		result PASS "$name (${seconds}s)"
		return 0
		;;
	"$cannot_run")
		skip "$name" "$(tail -n 1 "$work/output" | sed 's/^check-[a-z]*: //')" "$command"
		;;
	*)
		failed=$((failed + 1))
		cat "$work/output"
		result FAIL "$name (${seconds}s). Repeat: $command"
		;;
	esac
	return 1
}

echo "verify: checking $description"
check 'No test files or testdata' '' 'sh scripts/lint.sh tests'
check 'Files' '' 'sh scripts/lint.sh files'
check 'Spelling' '' 'sh scripts/lint.sh spelling'
check 'actionlint' "$docker" 'sh scripts/lint.sh actionlint'
check 'zizmor' "$docker" 'sh scripts/lint.sh zizmor'
check 'Shell' "$docker" 'sh scripts/lint.sh shell'
check 'Markdown' "$docker" 'sh scripts/lint.sh markdown'
check 'Links' "$docker" 'sh scripts/lint.sh links'
check 'Secrets in the whole history' "$commits" 'sh scripts/lint.sh secrets'
check 'No comments' "$go" 'sh scripts/lint.sh comments'
check 'Required checks' "${docker:-$(without jq)}" 'sh scripts/lint.sh required-checks'
check 'Specifications' "${docker:-$(without jq)}" 'sh scripts/lint.sh specifications'
check 'Go: modules' "$go" 'sh scripts/check-go.sh modules'
check 'Go: lint' "$docker" 'sh scripts/lint.sh go'
check 'Node: the shipped version' "$served" 'sh scripts/check-node.sh shipped'
check 'Node: the oldest version' "$served" 'sh scripts/check-node.sh oldest'
packages=$node
[ -n "$packages" ] || [ -d node_modules ] || packages="the development packages aren't installed; run npm ci --ignore-scripts"
check 'Architecture' "$packages" 'sh scripts/check-arch.sh'
own_image=
own_image_missing="the image for this machine's processor wasn't built"
if check 'Build (ubuntu-24.04): the image' "${docker:-$served}" "sh scripts/check-image.sh rehearse linux/amd64 $amd64_image" && [ "$(uname -m)" = x86_64 ]; then
	own_image=$amd64_image own_image_missing=
fi
if check 'Cross-builds' "${docker:-$served}" "sh scripts/check-image.sh rehearse linux/arm64 $arm64_image" && [ "$(uname -m)" != x86_64 ]; then
	own_image=$arm64_image own_image_missing=
fi
check 'Build (ubuntu-24.04): the specifications' "${docker:-$own_image_missing}" "sh scripts/check-proctor.sh run ${own_image:-$amd64_image}"
check 'Release archives' "${docker:-$(without jq)}" 'sh scripts/check-release.sh'
check 'Vulnerabilities: npm' "$node" 'sh scripts/check-node.sh vulnerabilities'
check 'Vulnerabilities: Go' "$go" 'sh scripts/check-go.sh vulnerabilities'
sh scripts/tree-state.sh >"$work/after" 2>&1
check 'The checkout is as it was' '' "diff '$work/before' '$work/after'"

echo
echo "verify: $passed passed, $failed failed, $not_run not run"
cat "$work/results"
echo "Only GitHub can run: the Claude review, Linked issue, Workflow guard, Breaking label, Proctor's approval, build, verify and verdict in authoritative mode, and a release's attestations."
if [ "$((failed + not_run))" -gt 0 ]; then
	echo 'verify: not everything passed'
	exit 1
fi
echo 'verify: everything passed'
