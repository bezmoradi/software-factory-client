#!/bin/sh
cd "$(dirname -- "$0")/.." || exit 1
MARKDOWNLINT_IMAGE=docker.io/davidanson/markdownlint-cli2:v0.18.1@sha256:173cb697a255a8a985f2c6a83b4f7a8b3c98f4fb382c71c45f1c52e4d4fed63a
LYCHEE_IMAGE=docker.io/lycheeverse/lychee:0.24.2@sha256:e2d19e57cf6ab037026f20b8e449a1f30d9d7f81eef4194763aab2eab20bd28d
GITLEAKS_IMAGE=ghcr.io/gitleaks/gitleaks:v8.30.1@sha256:c00b6bd0aeb3071cbcb79009cb16a60dd9e0a7c60e2be9ab65d25e6bc8abbb7f
GOLANGCI_LINT_IMAGE=docker.io/golangci/golangci-lint:v2.16.0@sha256:8e228091f8898f4c47250baee41ec2a45efe3a4e8d34872a3d041b05ce86ff93
TYPOS_VERSION=1.52.0
usage='usage: scripts/check.sh no-tests|no-comments|go-lint|files|review-workflow|markdown|links|secrets|spelling'

case ${1:-} in
no-tests) sh scripts/check-no-tests.sh ;;
no-comments) cd scripts/nocomments && go vet . && sh ../files.sh | go run . -root ../.. ;;
go-lint) docker run --rm --network none -v "$PWD:/repo:ro" -w /repo/scripts/nocomments "$GOLANGCI_LINT_IMAGE" golangci-lint run ./... ;;
files) sh scripts/check-files.sh ;;
review-workflow) sh scripts/check-review-workflow.sh ;;
markdown) sh scripts/files.sh '*.md' | xargs -0 docker run --rm --network none -v "$PWD:/workdir:ro" -w /workdir "$MARKDOWNLINT_IMAGE" ;;
links) sh scripts/files.sh '*.md' | xargs -0 docker run --rm --network none -v "$PWD:/input:ro" -w /input "$LYCHEE_IMAGE" --offline --include-fragments --no-progress ;;
secrets) sh scripts/scan-secrets.sh "$GITLEAKS_IMAGE" ;;
spelling)
	command -v typos >/dev/null || {
		echo "spelling: typos isn't installed; install typos $TYPOS_VERSION from https://github.com/crate-ci/typos"
		exit 1
	}
	typos --version | grep -qx "typos-cli $TYPOS_VERSION" || echo "spelling: CI runs typos $TYPOS_VERSION; this is $(typos --version)"
	sh scripts/files.sh | xargs -0 typos --config .typos.toml
	;;
*)
	echo "$usage" >&2
	exit 2
	;;
esac
