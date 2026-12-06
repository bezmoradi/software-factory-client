# Development

```bash
npm ci
npm run check   # type checks, the page's module rules, and its form, request and inline-code checks
npm run build   # build the page into dist/
npm run serve   # start without building again
npm run dev     # watch mode: rebuild the page on every save and serve the new build
```

For a change to both the engine and the page, run the engine's own watch mode beside this one:

```bash
cd ../software-factory && make dev
cd ../software-factory-client && npm run dev
```

`npm run dev` starts no engine, and doesn't reload the browser: reload it after `Rebuilt.` A save that doesn't build leaves the last build served.

The page's rules (module layout, stylesheets, forms, accessibility) are in [`.claude/rules/web-page.md`](../.claude/rules/web-page.md), and its time budgets in [`.claude/rules/performance-budgets.md`](../.claude/rules/performance-budgets.md).

## The image

`docker build --target runtime -t software-factory-client:local .` builds the page's image: it runs `npm run check` and `npm run build`, then keeps only `dist/`, `server/` and Node.js (without npm), and runs as the `node` user. `compose.yaml` names the release's image by a placeholder digest, which a release fills in. CI's **Image** job builds it on every pull request and fetches the page from it.

## Releasing

A release publishes the page's image and an `install.sh` that installs the engine release `engine.json` pins and then the page. Set `version` in `package.json`, merge it, tag that commit on `main` with `v` and the version, push the tag, and approve the `release` deployment.

`.github/workflows/release.yml` then, like the engine's: refuses a run the owner didn't start, a commit not on `main`, a tag that isn't `v` plus `package.json`'s version, or a version already published; builds the image for linux/amd64 and linux/arm64 with no cache and pushes it by digest only; starts it on both and fetches the page; writes `compose.yaml` with the digest and `install.sh` with the versions and SHA-256 sums (`scripts/release-files.sh`, which also refuses a `compose.yaml` that isn't one read-only `client` service on that digest, on `127.0.0.1` and the engine's network); signs the image with cosign, attests the image and both files, tags the image with the version, attests an SPDX SBOM per platform, and creates the GitHub release with both files.

Pin a new engine release in `engine.json` (its version and the SHA-256 of its `install.sh`, checked with `gh attestation verify`) before releasing a client that needs it.

What the owner sets on GitHub, once:

1. The environment `release` (Settings, Environments): the owner as its required reviewer, and deployments limited to tags matching `v*`.
2. A tag ruleset so only the repository's admin role creates, moves or deletes `refs/tags/v*`.
3. After the first release: make the package `software-factory-client` public in its package settings, since GHCR makes a new package private and the install pulls anonymously.
4. Immutable releases (Settings, General, Releases), so a published release's files and tag can't be replaced.
