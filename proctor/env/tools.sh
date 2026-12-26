FAKE_IMAGE=docker.io/library/node:26.14.0-slim@sha256:0266f6c9d930c7e62881a56f737231ea23fc02b0e96703da0784a09032f71389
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
