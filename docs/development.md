# Development

## Build from source

```sh
git clone https://github.com/bezmoradi/software-factory.git
git clone https://github.com/bezmoradi/software-factory-client.git
cd software-factory-client
npm ci
SF_ENGINE_DIR="$(cd ../software-factory && pwd)" npm start
```

`SF_ENGINE_DIR` runs `make up` in the engine's checkout instead of starting the release `engine.json` pins. Without it, `npm start` starts that release.

```sh
npm run build   # build the page into dist/
npm run serve   # start without building again
npm run dev     # watch mode: rebuild the page on every save and serve the new build
```

For a change to both the engine and the page, run the engine's own watch mode beside this one:

```sh
cd ../software-factory && make dev
cd ../software-factory-client && npm run dev
```

`npm run dev` starts no engine, and doesn't reload the browser: reload it after `Rebuilt.` A save that doesn't build leaves the last build served.

## Check a change

There are no automated tests.

```sh
npm run check   # type checks, the page's module rules, and its form, request and inline-code checks
npm run build
```

Then try the change against an engine, with `npm start` and `SF_ENGINE_DIR`, or `npm run dev` beside the engine's `make dev`. The page's rules (module layout, stylesheets, forms, accessibility) are in [`.claude/rules/web-page.md`](../.claude/rules/web-page.md), and its time budgets in [`.claude/rules/performance-budgets.md`](../.claude/rules/performance-budgets.md).

CI runs `npm run check`, the build and a start of the server on Node.js 22.18.0 and 26.13.1; actionlint, zizmor and shellcheck; the release files with a stand-in digest; and the **Image** job. All four must pass before a pull request merges.

## Build the image locally

`docker build --target runtime -t software-factory-client:local .` builds the page's image: it runs `npm run check` and `npm run build`, then keeps only `dist/`, `server/` and Node.js (without npm), and runs as the `node` user. `compose.yaml` names the release's image by a placeholder digest, which a release fills in. CI's **Image** job builds it on every pull request and fetches the page from it.

## How it fits together

- `server/start.ts` starts the engine: the release `engine.json` pins, whose `install.sh` it checks by SHA-256 before running it; or `make up` in `SF_ENGINE_DIR`; or none, with `SF_ENGINE_URL`, as in the container. It passes `SF_CLIENT_ORIGIN`, the page's address, which the engine accepts besides its own.
- `server/main.ts` serves the built page with a strict Content-Security-Policy, keeps the page's settings (`/api/prefs`, saved in `SF_CLIENT_STATE`) and answers the user guide (`/api/docs`, from `docs.md`). It forwards every other `/api/…` request to the engine with the engine's `Host` and the browser's `Origin`, so the engine's own checks still apply, and it refuses any `Host` but its own and any other site's `Origin`.
- It listens on `127.0.0.1`. In the container it listens on `0.0.0.0` (`SF_CLIENT_LISTEN`), which Compose publishes on `127.0.0.1` only, and reaches the engine at `engine-page:8080` on the engine's network (`SF_ENGINE_DIAL`) while it still sends the `Host` the engine answers at, so the engine needs no setting for it.
- `/api/prefs` and `/api/docs` don't need the engine's page key: the server can't check it, and they hold only the theme, text size, bar side and key setting, and a public guide.

## Releasing

A release publishes the page's image and an `install.sh` that installs the engine release `engine.json` pins and then the page. Set `version` in `package.json`, merge it, tag that commit on `main` with `v` and the version, push the tag, and approve the `release` deployment.

`.github/workflows/release.yml` then, like the engine's: refuses a run the owner didn't start, a commit not on `main`, a tag that isn't `v` plus `package.json`'s version, or a version already published; builds the image for linux/amd64 and linux/arm64 with no cache and pushes it by digest only; starts it on both and fetches the page; writes `compose.yaml` with the digest and `install.sh` with the versions and SHA-256 sums (`scripts/release-files.sh`, which also refuses a `compose.yaml` that isn't one read-only `client` service on that digest, on `127.0.0.1` and the engine's network); signs the image with cosign, attests the image and both files, tags the image with the version, attests an SPDX SBOM per platform, and creates the GitHub release with both files.

Pin a new engine release in `engine.json` (its version and the SHA-256 of its `install.sh`, checked with `gh attestation verify`) before releasing a client that needs it.

What the owner sets on GitHub, once:

1. The environment `release` (Settings, Environments): the owner as its required reviewer, and deployments limited to tags matching `v*`.
2. A tag ruleset so only the repository's admin role creates, moves or deletes `refs/tags/v*`.
3. After the first release: make the package `software-factory-client` public in its package settings, since GHCR makes a new package private and the install pulls anonymously.
4. Immutable releases (Settings, General, Releases), so a published release's files and tag can't be replaced.
