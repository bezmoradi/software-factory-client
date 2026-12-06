#!/bin/sh
set -eu
here=$(cd "$(dirname -- "$0")" && pwd)
root=$(dirname -- "$here")
usage='usage: scripts/release-files.sh <version> <image> <sha256:digest> <output folder>'
[ $# = 4 ] || {
	echo "$usage" >&2
	exit 2
}
version=$1
image=$2
digest=$3
out=$4
placeholder='@sha256:0000000000000000000000000000000000000000000000000000000000000000'

fail() {
	echo "release-files: $1" >&2
	exit 1
}

printf '%s\n' "$version" | grep -Eqx '[0-9]+\.[0-9]+\.[0-9]+' || fail "not a version MAJOR.MINOR.PATCH: $version"
[ "$image" = ghcr.io/bezmoradi/software-factory-client ] || fail "not the client's image: $image"
printf '%s\n' "$digest" | grep -Eqx 'sha256:[0-9a-f]{64}' || fail "not a sha256 digest: $digest"
[ -d "$out" ] || fail "no such folder: $out"

engine_version=$(jq -er '.version | select(test("^[0-9]+\\.[0-9]+\\.[0-9]+$"))' "$root/engine.json") || fail "engine.json pins no engine version MAJOR.MINOR.PATCH"
engine_install_sha256=$(jq -er '.installSha256 | select(test("^[0-9a-f]{64}$"))' "$root/engine.json") || fail "engine.json pins no SHA-256 of the engine's install.sh"

[ "$(grep -cF "  image: $image$placeholder" "$root/compose.yaml")" = 1 ] || fail "compose.yaml doesn't name $image$placeholder exactly once"
sed "s|  image: $image$placeholder|  image: $image@$digest|" "$root/compose.yaml" >"$out/compose.yaml"
[ "$(grep -cxF "    image: $image@$digest" "$out/compose.yaml")" = 1 ] || fail "$out/compose.yaml doesn't name $image@$digest"

docker compose -f "$out/compose.yaml" config --format json >"$out/compose.json" || fail "docker compose doesn't read $out/compose.yaml"
problems=$(jq -r --arg image "$image@$digest" '
  def need(cond; why): if cond then empty else why end;
  .services as $s
  | need(($s | keys) == ["client"]; "the only service must be client"),
    ($s.client // {} | with_entries(select(.value != null))) as $c
    | need(($c | keys - ["cap_drop", "environment", "healthcheck", "image", "networks", "ports", "pull_policy", "read_only", "restart", "security_opt", "tmpfs", "volumes"]) == []; "the client has a key the release doesn'"'"'t allow: \($c | keys | join(", "))"),
      need($c.image == $image; "the client must run \($image)"),
      need($c.pull_policy == "missing"; "pull_policy must be missing"),
      need($c.read_only == true; "the client must be read_only"),
      need($c.cap_drop == ["ALL"]; "cap_drop must be [ALL]"),
      need($c.security_opt == ["no-new-privileges:true"]; "security_opt must be [no-new-privileges:true]"),
      need(($c.ports | length) == 1 and ($c.ports | all(.host_ip == "127.0.0.1")); "the one port must be on 127.0.0.1"),
      need(($c.volumes | length) == 1 and ($c.volumes | all(.type == "volume" and .target == "/state")); "the one mount must be the state volume at /state"),
      need(($c.networks | keys) == ["engine"]; "the client must be on the engine network alone"),
      need((.networks.engine.external == true) and (.networks.engine.name == "software-factory_outside"); "the engine network must be the engine'"'"'s software-factory_outside"),
      need((.volumes | keys) == ["state"] and (.volumes.state.external // false) == false; "the one volume must be state, not external"),
      need(($c.environment | keys) == ["SF_CLIENT_PORT", "SF_ENGINE_URL"]; "the client takes only SF_CLIENT_PORT and SF_ENGINE_URL")
' "$out/compose.json") || fail "jq couldn't check $out/compose.json"
rm -f "$out/compose.json"
[ -z "$problems" ] || fail "$out/compose.yaml isn't what a release allows: $problems"

if command -v sha256sum >/dev/null 2>&1; then
	sum=$(sha256sum "$out/compose.yaml")
else
	sum=$(shasum -a 256 "$out/compose.yaml")
fi
compose_sha256=${sum%% *}
template="$root/scripts/install.sh"
for p in "version='@VERSION@'" "compose_sha256='@COMPOSE_SHA256@'" "engine_version='@ENGINE_VERSION@'" "engine_install_sha256='@ENGINE_INSTALL_SHA256@'"; do
	[ "$(grep -cxF "$p" "$template")" = 1 ] || fail "$template doesn't hold the line $p exactly once"
done
sed -e "s|^version='@VERSION@'\$|version='$version'|" \
	-e "s|^compose_sha256='@COMPOSE_SHA256@'\$|compose_sha256='$compose_sha256'|" \
	-e "s|^engine_version='@ENGINE_VERSION@'\$|engine_version='$engine_version'|" \
	-e "s|^engine_install_sha256='@ENGINE_INSTALL_SHA256@'\$|engine_install_sha256='$engine_install_sha256'|" "$template" >"$out/install.sh"
if grep -q '@[A-Z0-9_]*@' "$out/install.sh" || ! sh -n "$out/install.sh"; then
	rm -f "$out/install.sh"
	fail "$out/install.sh still holds a placeholder or doesn't parse"
fi
echo "release-files: wrote $out/compose.yaml ($compose_sha256) and $out/install.sh for $version, with the engine $engine_version"
