#!/bin/sh
set -eu
here=$(cd "$(dirname "$0")" && pwd)
. "$here/tools.sh"

if [ -n "${APP_IMAGE:-}" ]; then
  need docker
  docker image inspect "$APP_IMAGE" >/dev/null
  docker image inspect "$FAKE_IMAGE" >/dev/null 2>&1 || docker pull --quiet "$FAKE_IMAGE" >/dev/null
  exit 0
fi

if [ "$(pwd -P)" != "$(cd "$PROCTOR_CHECKOUT" && pwd -P)" ]; then
  echo "prepare.sh: no APP_IMAGE; the workflow passes it with --environment-var, and only a local run builds the page from the checkout" >&2
  exit 1
fi
need node npm
[ -d node_modules ] || npm ci --ignore-scripts
npm run build
