#!/bin/sh
set -u
here=$(cd "$(dirname "$0")" && pwd)
. "$here/tools.sh"
dir=$PROCTOR_INSTANCE_DIR
name=$PROCTOR_INSTANCE_NAME
status=0

if [ "$(cat "$dir/mode" 2>/dev/null)" = docker ]; then
  for c in page-ok page-refuse page-down engine-ok engine-refuse sender; do
    docker rm --force "$name-$c" >/dev/null 2>&1 || true
  done
  docker network rm "$name" >/dev/null 2>&1 || true
  if [ -n "$(docker ps --all --quiet --filter "name=^$name-")" ] || docker network inspect "$name" >/dev/null 2>&1; then
    echo "down.sh: the containers or the network $name are still there" >&2
    status=1
  fi
fi

for p in page-ok page-refuse page-down engine-ok engine-refuse sender; do
  pidfile=$dir/$p.pid
  if [ -f "$pidfile" ]; then
    pid=$(cat "$pidfile")
    if ps -p "$pid" -o args= 2>/dev/null | grep -q '^node '; then
      kill "$pid" || status=1
    fi
    rm -f "$pidfile"
  fi
done
exit "$status"
