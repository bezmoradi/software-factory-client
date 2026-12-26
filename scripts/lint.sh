#!/bin/sh
cd "$(dirname -- "$0")/.." || exit 2
actionlint_image=docker.io/rhysd/actionlint:1.7.12@sha256:b1934ee5f1c509618f2508e6eb47ee0d3520686341fec936f3b79331f9315667
zizmor_image=ghcr.io/zizmorcore/zizmor:1.33.1@sha256:ecd3ffe6158de1322e05a044ed43749bee12b1dccb7e1a7859bc6ac4b2a1c516
shellcheck_image=docker.io/koalaman/shellcheck:v0.12.0@sha256:58f379f5dc85dd049c9795f66706745f7cf9c8638f5149f4a5b87c0d42de4149
markdownlint_image=docker.io/davidanson/markdownlint-cli2:v0.24.2@sha256:c768e94d8bb161c449bde28f60656929ca1f02c3010a405f65c9cac71563a889
lychee_image=docker.io/lycheeverse/lychee:0.24.2@sha256:e2d19e57cf6ab037026f20b8e449a1f30d9d7f81eef4194763aab2eab20bd28d
golangci_image=docker.io/golangci/golangci-lint:v2.16.0@sha256:8e228091f8898f4c47250baee41ec2a45efe3a4e8d34872a3d041b05ce86ff93
yq_image=docker.io/mikefarah/yq:4.55.1@sha256:fa87b3ad7c976c0bed64906caf15d7038da29b47d70259a613aa7694de6dc71b
typos_version=1.52.0
gitleaks_version=8.30.1
repo=$(pwd)
work=$(mktemp -d "${TMPDIR:-/tmp}/lint.XXXXXX") || exit 2
trap 'rm -rf "$work"' EXIT
trap 'exit 1' HUP INT TERM

list() {
	sh scripts/files.sh "$@" >"$work/list" || exit 1
}

in_container() {
	image=$1
	shift
	docker run --rm --network none -v "$repo:/repo:ro" -w /repo "$image" "$@"
}

on_listed_files() {
	image=$1
	shift
	xargs -0 docker run --rm --network none -v "$repo:/repo:ro" -w /repo "$image" "$@" <"$work/list"
}

sha256_of() {
	if command -v sha256sum >/dev/null 2>&1; then
		sha256sum "$1" | cut -d ' ' -f 1
	else
		shasum -a 256 "$1" | cut -d ' ' -f 1
	fi
}

install_tool() {
	name=$1 url=$2 want=$3
	curl -fsSL --retry 3 -o "$work/$name.tar.gz" "$url" || {
		echo "lint: couldn't download $url"
		exit 1
	}
	got=$(sha256_of "$work/$name.tar.gz")
	[ "$got" = "$want" ] || {
		echo "lint: $url has the SHA-256 $got, not the pinned $want"
		exit 1
	}
	mkdir "$work/$name" && tar -xzf "$work/$name.tar.gz" -C "$work/$name" || exit 1
}

no_download() {
	echo "lint: no pinned download of $1 for $(uname -s) on $(uname -m)"
	exit 1
}

spelling() {
	case $(uname -s)-$(uname -m) in
	Linux-x86_64) build=x86_64-unknown-linux-musl sum=6155d4114f9a0f5b8f6d4fda96266c9d5f6add71df80da7f684ee5e72eb14588 ;;
	Linux-aarch64) build=aarch64-unknown-linux-musl sum=63b7d4478d467a61fe47cdb3162f720c6797856e61a04f7e125d1cdc282488b8 ;;
	Darwin-x86_64) build=x86_64-apple-darwin sum=8de057f425909b02c0184892539755d70ecc3244c4b214ae9382cedd691127e0 ;;
	Darwin-arm64) build=aarch64-apple-darwin sum=90724dd2905cb1ce033343c71ed60e52fe898674f882803e3110cd228e09e1c5 ;;
	*) no_download typos ;;
	esac
	list
	install_tool typos "https://github.com/crate-ci/typos/releases/download/v$typos_version/typos-v$typos_version-$build.tar.gz" "$sum"
	xargs -0 "$work/typos/typos" --isolated --config .typos.toml <"$work/list"
}

secrets() {
	case $(uname -s)-$(uname -m) in
	Linux-x86_64) build=linux_x64 sum=551f6fc83ea457d62a0d98237cbad105af8d557003051f41f3e7ca7b3f2470eb ;;
	Linux-aarch64) build=linux_arm64 sum=e4a487ee7ccd7d3a7f7ec08657610aa3606637dab924210b3aee62570fb4b080 ;;
	Darwin-x86_64) build=darwin_x64 sum=dfe101a4db2255fc85120ac7f3d25e4342c3c20cf749f2c20a18081af1952709 ;;
	Darwin-arm64) build=darwin_arm64 sum=b40ab0ae55c505963e365f271a8d3846efbc170aa17f2607f13df610a9aeb6a5 ;;
	*) no_download gitleaks ;;
	esac
	[ "$(git rev-parse --is-shallow-repository)" = false ] || {
		echo "lint: this clone holds only part of the history; run git fetch --unshallow, then repeat the check"
		exit 1
	}
	install_tool gitleaks "https://github.com/gitleaks/gitleaks/releases/download/v$gitleaks_version/gitleaks_${gitleaks_version}_$build.tar.gz" "$sum"
	git_dir=$(git rev-parse --absolute-git-dir) || exit 1
	history='--full-history --text -m --diff-filter=d HEAD'
	git log -p $history >/dev/null || {
		echo "lint: git can't read the history, so gitleaks would scan nothing"
		exit 1
	}
	"$work/gitleaks/gitleaks" git --config .gitleaks.toml --log-opts="$history" --ignore-gitleaks-allow --gitleaks-ignore-path "$work/no-ignore-file" --redact --no-banner --no-color --verbose "$git_dir" >"$work/scan" 2>&1
	code=$?
	cat "$work/scan"
	[ "$code" = 0 ] || exit "$code"
	grep -Eq '(^|[^0-9])[1-9][0-9]* commits scanned' "$work/scan" || {
		echo "lint: gitleaks scanned no commits"
		exit 1
	}
}

case ${1:-} in
tests) sh scripts/check-no-tests.sh ;;
files) sh scripts/check-files.sh ;;
spelling) spelling ;;
actionlint) in_container "$actionlint_image" -config-file /dev/null ;;
zizmor) docker run --rm -e GH_TOKEN -v "$repo:/repo:ro" -w /repo "$zizmor_image" --config .github/zizmor.yml --collect all --strict-collection --no-progress --color never .github ;;
shell)
	list '*.sh' '.githooks/*'
	on_listed_files "$shellcheck_image" --norc -s sh -S warning
	;;
markdown)
	list '*.md'
	mkdir "$work/markdown" && tar --null -cf - -T "$work/list" | tar -xf - -C "$work/markdown" && cp .markdownlint-cli2.jsonc "$work/markdown/" || exit 1
	chmod 755 "$work"
	repo=$work/markdown
	on_listed_files "$markdownlint_image" --config .markdownlint-cli2.jsonc
	;;
links)
	list '*.md'
	xargs -0 printf '/repo/%s\0' <"$work/list" >"$work/pages"
	xargs -0 docker run --rm --network none -v "$repo:/repo:ro" -w / "$lychee_image" --config /dev/null --offline --include-fragments --no-progress <"$work/pages"
	;;
secrets) secrets ;;
comments)
	list
	cd scripts/nocomments && GOWORK=off go run . -root "$repo" <"$work/list"
	;;
required-checks)
	list '.github/workflows/*.yml' '.github/workflows/*.yaml'
	on_listed_files "$yq_image" --output-format json --indent 0 '{"file": filename, "workflow": .}' >"$work/workflows" || exit 2
	sh scripts/check-required.sh "$work/workflows"
	;;
specifications)
	list 'proctor/specs/*.yaml'
	on_listed_files "$yq_image" --output-format json --indent 0 '{"file": filename, "specification": .}' >"$work/specifications" || exit 2
	sh scripts/check-specifications.sh "$work/specifications"
	;;
go) docker run --rm --network none -e GOWORK=off -v "$repo:/repo:ro" -w /repo/scripts/nocomments "$golangci_image" golangci-lint run --config /repo/.golangci.yml ./... ;;
*)
	echo 'usage: scripts/lint.sh tests|files|spelling|actionlint|zizmor|shell|markdown|links|secrets|comments|required-checks|specifications|go' >&2
	exit 2
	;;
esac
