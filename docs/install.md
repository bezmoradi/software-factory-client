# Install

## What you need

- Docker Engine 28 or later with Docker Compose 2.24.4 or later (not 5.1.4), on an `amd64` or `arm64` computer: Docker Desktop on macOS or Windows (in a WSL terminal), or Docker Engine with the Compose plugin on Linux.
- `curl`, and `sha256sum` or `shasum`.
- A Claude subscription or an Anthropic API key, and a git repository reachable over `https://` with a token to push.

[What you need](../docs.md#what-you-need) in the guide has the details, such as memory.

## One command

```bash
curl -fsSL https://github.com/bezmoradi/software-factory-client/releases/latest/download/install.sh | sh
```

The script:

1. Checks curl, a SHA-256 tool, Docker and Compose.
2. Downloads the engine release this client release pins, checks its `install.sh` against the SHA-256 it carries, and runs it. That starts the Compose project `software-factory` from `~/software-factory` (or `SF_HOME`), trusting the page at `http://127.0.0.1:7790`.
3. Downloads this release's `compose.yaml` into `~/software-factory-client` (or `SF_CLIENT_HOME`, which can't be a git clone), checks its SHA-256, and starts the Compose project `software-factory-client`: the page's server, in a container on the engine's network, published on `127.0.0.1` only.
4. Opens <http://127.0.0.1:7790>.

A download that doesn't match its SHA-256 is removed and changes nothing. Run the command again to upgrade both; volumes, with your projects, tokens, logins and the page's settings, are kept.

Put settings before `sh`: `SF_CLIENT_PORT=7791 sh install.sh`.

| Variable | Default | Purpose |
|---|---|---|
| `SF_CLIENT_PORT` | `7790` | The page's port on `127.0.0.1`; the engine is started to trust it |
| `SF_CLIENT_HOME` | `~/software-factory-client` | Where the page's `compose.yaml` is kept |
| `SF_CLIENT_OPEN` | empty | `0` doesn't open the browser |
| `SF_HOME`, `SF_PORT` and the engine's other settings | | Passed to the engine's install script; see [Configuration](../docs.md#configuration) |

To stop both, keeping the data: `docker compose -p software-factory-client down && docker compose -p software-factory down`.

## Check what you install

With a signed-in [`gh`](https://cli.github.com/), check that this repository's release workflow built the script for that tag, then run it:

```bash
curl -fsSLO https://github.com/bezmoradi/software-factory-client/releases/download/v<version>/install.sh
gh attestation verify install.sh -R bezmoradi/software-factory-client --signer-workflow bezmoradi/software-factory-client/.github/workflows/release.yml --source-ref refs/tags/v<version>
sh install.sh
```

The script carries the SHA-256 of the engine's `install.sh` and of the page's `compose.yaml`, and `compose.yaml` names the page's image by digest. To check that image (optional), with [cosign](https://docs.sigstore.dev/cosign/system_config/installation/):

```bash
cosign verify ghcr.io/bezmoradi/software-factory-client@sha256:<image digest> --certificate-identity https://github.com/bezmoradi/software-factory-client/.github/workflows/release.yml@refs/tags/v<version> --certificate-oidc-issuer https://token.actions.githubusercontent.com
gh attestation verify oci://ghcr.io/bezmoradi/software-factory-client@sha256:<image digest> -R bezmoradi/software-factory-client
```

[Check what you install](../docs.md#check-what-you-install) in the guide checks the engine's files the same way.

## From a clone, with Node.js

To run the page from source, you need Node.js 22.18 or later and git besides Docker:

```bash
git clone https://github.com/bezmoradi/software-factory-client.git
cd software-factory-client
npm ci
npm start
```

`npm start` builds the page, starts the engine release `engine.json` pins (it downloads that release's `install.sh` and runs it only if its SHA-256 is the pinned one), serves the page at <http://127.0.0.1:7790> and opens it. Ctrl-C stops the page's server and leaves the engine running. Stop the page's container first (`docker compose -p software-factory-client down`), since both use port 7790.

To start the engine from a checkout instead:

```bash
git clone https://github.com/bezmoradi/software-factory.git ../software-factory
SF_ENGINE_DIR="$(cd ../software-factory && pwd)" npm start
```

[Run it with Docker](../docs.md#run-it-with-docker) has the other ways to start, and the settings `npm start` reads: `SF_CLIENT_PORT`, `SF_ENGINE_DIR`, `SF_ENGINE_URL`, `SF_CLIENT_STATE` and `SF_CLIENT_OPEN`.

## How it fits together

- `server/start.ts` starts the engine: the release `engine.json` pins; or `make up` in `SF_ENGINE_DIR`; or none, with `SF_ENGINE_URL`. It passes `SF_CLIENT_ORIGIN`, the page's address, which the engine accepts besides its own. In the container, `SF_ENGINE_URL` is set, so it starts none.
- `server/main.ts` serves the built page with a strict Content-Security-Policy, keeps the page's settings (`/api/prefs`, saved in `SF_CLIENT_STATE`) and answers the user guide (`/api/docs`, from `docs.md`). It forwards every other `/api/…` request to the engine with the engine's `Host` and the browser's `Origin`, so the engine's own checks still apply, and it refuses any `Host` but its own and any other site's `Origin`. It listens on `127.0.0.1`; in the container it listens on `0.0.0.0` (`SF_CLIENT_LISTEN`), and Compose publishes it on `127.0.0.1` only, and it reaches the engine at `engine-page:8080` on the engine's network (`SF_ENGINE_DIAL`) while sending the `Host` the engine answers at.
- `/api/prefs` and `/api/docs` don't need the engine's page key: the server can't check it, and they hold only the theme, text size, bar side and key setting, and a public guide.
