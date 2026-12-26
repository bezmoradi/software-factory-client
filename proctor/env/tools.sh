FAKE_IMAGE=docker.io/library/node:26.15.0-slim@sha256:d1bc497dd8ceb2b022365a924f667bca16d1cfe64079911ede70f426a8346818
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
