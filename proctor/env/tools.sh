FAKE_IMAGE=docker.io/library/node:26.13.1-slim@sha256:abe7e5a82b61a8ef67b315b85497c9e65173387ccf2f4a029248184b8e020be5
export FAKE_IMAGE

if ! command -v docker >/dev/null 2>&1 && [ -x /Applications/Docker.app/Contents/Resources/bin/docker ]; then
  PATH="$PATH:/Applications/Docker.app/Contents/Resources/bin"
  export PATH
fi

need() {
  missing=
  for tool in "$@"; do
    command -v "$tool" >/dev/null 2>&1 || missing="$missing $tool"
  done
  [ -z "$missing" ] || { echo "the environment scripts need these on PATH:$missing" >&2; exit 1; }
}
