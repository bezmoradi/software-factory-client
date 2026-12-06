# Installation

```sh
curl -fsSL https://github.com/bezmoradi/software-factory-client/releases/latest/download/install.sh | sh
```

The script:

- stops with one line when `curl`, `sha256sum` or `shasum`, Docker Engine 28 or later, or Docker Compose 2.24.4 or later is missing (see [Requirements](#requirements));
- downloads the engine release this client release pins, checks its `install.sh` against the SHA-256 written into the script, and runs it with the page's address, which starts the Compose project `software-factory` from `~/software-factory`;
- downloads this release's `compose.yaml` into `~/software-factory-client`, checks its SHA-256, and starts the Compose project `software-factory-client`: the page's server, in a read-only container on the engine's network, published on `127.0.0.1` only;
- opens <http://127.0.0.1:7790>;
- removes a download that doesn't match its SHA-256 and changes nothing else.

## Install somewhere else

Put settings before `sh`:

```sh
curl -fsSL https://github.com/bezmoradi/software-factory-client/releases/latest/download/install.sh | SF_CLIENT_PORT=7791 SF_CLIENT_HOME=/srv/sf-client sh
```

`SF_CLIENT_HOME` can't be a git clone. The engine's settings, such as `SF_HOME` and `SF_PORT`, pass through to its install script. [Settings](../reference/settings.md) lists them all.

## Update

Run the command again. It installs the engine release the newest client pins, then the newest page, and keeps the volumes, with your projects, tokens, logins and the page's settings.

## Check the script first

With a signed-in [`gh`](https://cli.github.com/), check that this repository's release workflow built the script for that tag, then run it:

```sh
curl -fsSLO https://github.com/bezmoradi/software-factory-client/releases/download/v<version>/install.sh
gh attestation verify install.sh -R bezmoradi/software-factory-client --signer-workflow bezmoradi/software-factory-client/.github/workflows/release.yml --source-ref refs/tags/v<version>
sh install.sh
```

The script carries the SHA-256 of the engine's `install.sh` and of the page's `compose.yaml`, and `compose.yaml` names the page's image by digest. To check that image too, with [cosign](https://docs.sigstore.dev/cosign/system_config/installation/):

```sh
cosign verify ghcr.io/bezmoradi/software-factory-client@sha256:<image digest> --certificate-identity https://github.com/bezmoradi/software-factory-client/.github/workflows/release.yml@refs/tags/v<version> --certificate-oidc-issuer https://token.actions.githubusercontent.com
gh attestation verify oci://ghcr.io/bezmoradi/software-factory-client@sha256:<image digest> -R bezmoradi/software-factory-client
```

[Check what you install](../../docs.md#check-what-you-install) in the guide checks the engine's files the same way.

## Run from a clone

To run the page from source, with Node.js 22.18 or later and git besides Docker:

```sh
git clone https://github.com/bezmoradi/software-factory-client.git
cd software-factory-client
npm ci
npm start
```

`npm start` builds the page, starts the engine release `engine.json` pins (it runs that release's `install.sh` only if its SHA-256 is the pinned one), serves the page at <http://127.0.0.1:7790> and opens it. Ctrl-C stops the page's server and leaves the engine running. Stop the page's container first, since both use port 7790. `SF_ENGINE_DIR` starts the engine from a checkout instead; see [Development](../development.md).

## Stop and remove

Stop both and keep the data:

```sh
docker compose -p software-factory-client down
docker compose -p software-factory down
```

`down -v` also deletes the volumes, and with them your projects, tokens, logins, reviews and the page's settings.

## Requirements

- Docker Engine 28 or later with Docker Compose 2.24.4 or later (not 5.1.4), on an `amd64` or `arm64` computer: Docker Desktop on macOS or Windows (in a WSL terminal), or Docker Engine with the Compose plugin on Linux.
- `curl`, and `sha256sum` or `shasum`.
- A Claude subscription or an Anthropic API key.
- A git repository reachable over `https://`, with a token to push.

[What you need](../../docs.md#what-you-need) in the guide has the rest, such as memory.
