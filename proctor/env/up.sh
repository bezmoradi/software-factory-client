#!/bin/sh
set -eu
umask 077
here=$(cd "$(dirname "$0")" && pwd)
. "$here/tools.sh"
need curl

i=$PROCTOR_INSTANCE
dir=$PROCTOR_INSTANCE_DIR
name=$PROCTOR_INSTANCE_NAME
ok_page=2771$i
ok_engine=2772$i
refuse_page=2773$i
refuse_engine=2774$i
down_page=2775$i
dead_engine=2776$i
fake=$here/../environments/fake-engine.mjs
pages="ok refuse down"
engines="ok refuse"
unset SF_ENGINE_DIR SF_ENGINE_DIAL SF_CLIENT_LISTEN SF_PORT

for e in $engines; do
  mkdir -p "$dir/engine-$e"
  : >"$dir/engine-$e/messages.jsonl"
done

host_engine() {
  FAKE_ENGINE_PORT=$2 FAKE_ENGINE_FILE="$dir/engine-$1/messages.jsonl" FAKE_ENGINE_MODE=$3 \
    node "$fake" </dev/null >>"$dir/engine-$1.log" 2>&1 &
  echo $! >"$dir/engine-$1.pid"
}

host_page() {
  mkdir -p "$dir/state-$1"
  (cd "$PROCTOR_CHECKOUT" && SF_CLIENT_PORT=$2 SF_ENGINE_URL="http://127.0.0.1:$3" SF_CLIENT_STATE="$dir/state-$1" SF_CLIENT_OPEN=0 exec node server/start.ts) \
    </dev/null >>"$dir/page-$1.log" 2>&1 &
  echo $! >"$dir/page-$1.pid"
}

docker_engine() {
  docker run --detach --name "$name-engine-$1" --network "$name" --network-alias "engine-$1" \
    --user "$(id -u):$(id -g)" --read-only --cap-drop ALL --security-opt no-new-privileges:true \
    --volume "$fake:/fake/fake-engine.mjs:ro" --volume "$dir/engine-$1:/records" \
    --env FAKE_ENGINE_PORT="$2" --env FAKE_ENGINE_FILE=/records/messages.jsonl --env FAKE_ENGINE_MODE="$3" --env FAKE_ENGINE_LISTEN=0.0.0.0 \
    "$FAKE_IMAGE" node /fake/fake-engine.mjs >/dev/null
}

docker_page() {
  docker run --detach --name "$name-page-$1" --network "$name" \
    --read-only --tmpfs /tmp --tmpfs /state:uid=1000,gid=1000,mode=0700 --cap-drop ALL --security-opt no-new-privileges:true \
    --publish "127.0.0.1:$2:$2" \
    --env SF_CLIENT_PORT="$2" --env SF_ENGINE_URL="http://127.0.0.1:$4" --env SF_ENGINE_DIAL="$3:$4" \
    "$APP_IMAGE" >/dev/null
}

engine_log() {
  if [ "$mode" = docker ]; then docker logs "$name-engine-$1" 2>&1; else cat "$dir/engine-$1.log"; fi
}

if [ -n "${APP_IMAGE:-}" ]; then
  mode=docker
  need docker
  echo docker >"$dir/mode"
  built=$(docker image inspect --format '{{.Id}}' "$APP_IMAGE")
  if [ -n "${APP_BUILT_DIGEST:-}" ] && [ "$built" != "$APP_BUILT_DIGEST" ]; then
    echo "up.sh: $APP_IMAGE is $built, not $APP_BUILT_DIGEST, the image the build job built" >&2
    exit 1
  fi
  docker network create "$name" >/dev/null
  docker_engine ok "$ok_engine" ok
  docker_engine refuse "$refuse_engine" refuse
  docker_page ok "$ok_page" engine-ok "$ok_engine"
  docker_page refuse "$refuse_page" engine-refuse "$refuse_engine"
  docker_page down "$down_page" engine-ok "$dead_engine"
else
  mode=host
  if [ "$(pwd -P)" != "$(cd "$PROCTOR_CHECKOUT" && pwd -P)" ]; then
    echo "up.sh: no APP_IMAGE; the workflow passes it with --environment-var, and only a local run starts the page from the checkout" >&2
    exit 1
  fi
  need node
  echo host >"$dir/mode"
  [ -f dist/index.html ] || { echo "up.sh: no built page in dist/; prepare.sh builds it" >&2; exit 1; }
  host_engine ok "$ok_engine" ok
  host_engine refuse "$refuse_engine" refuse
  host_page ok "$ok_page" "$ok_engine"
  host_page refuse "$refuse_page" "$refuse_engine"
  host_page down "$down_page" "$dead_engine"
fi

tries=0
until curl -fsS --noproxy '*' --max-time 2 -o /dev/null "http://127.0.0.1:$ok_page/" 2>/dev/null &&
  curl -fsS --noproxy '*' --max-time 2 -o /dev/null "http://127.0.0.1:$refuse_page/" 2>/dev/null &&
  curl -fsS --noproxy '*' --max-time 2 -o /dev/null "http://127.0.0.1:$down_page/" 2>/dev/null &&
  engine_log ok | grep -q 'listening' && engine_log refuse | grep -q 'listening'; do
  tries=$((tries + 1))
  if [ "$tries" -ge 60 ]; then
    echo "up.sh: the page's servers or the fake engines didn't start within 30 s; their logs:" >&2
    for e in $engines; do engine_log "$e" | tail -n 5 >&2; done
    for p in $pages; do
      if [ "$mode" = docker ]; then docker logs "$name-page-$p" 2>&1 | tail -n 5 >&2; else tail -n 5 "$dir/page-$p.log" >&2; fi
    done
    exit 1
  fi
  sleep 0.5
done

image=
if [ "$mode" = docker ]; then
  for p in $pages; do
    running=$(docker inspect --format '{{.Image}}' "$name-page-$p")
    if [ "$running" != "$built" ]; then
      echo "up.sh: $name-page-$p runs $running, not $built" >&2
      exit 1
    fi
  done
  image="image: { built_digest: \"$built\", running_digest: \"$running\" }"
fi

cat >"$dir/binding.yaml.part" <<YAML
environment: '$name'
drivers:
  http: { base_url: "http://127.0.0.1:$ok_page", user_agent: proctor-e2e, ready_path: /, virtual_hosts: ['other\\.localhost'] }
  down: { base_url: "http://127.0.0.1:$down_page", user_agent: proctor-e2e, ready_path: / }
  web: { base_url: "http://127.0.0.1:$ok_page", ready_path: / }
  webr: { base_url: "http://127.0.0.1:$refuse_page", ready_path: / }
  webd: { base_url: "http://127.0.0.1:$down_page", ready_path: / }
  engine: { file: '$dir/engine-ok/messages.jsonl' }
  enginer: { file: '$dir/engine-refuse/messages.jsonl' }
$image
YAML
mv -f "$dir/binding.yaml.part" "$dir/binding.yaml"
echo "instance $i ($mode): page $ok_page with engine $ok_engine, page $refuse_page with refusing engine $refuse_engine, page $down_page with no engine at $dead_engine"
