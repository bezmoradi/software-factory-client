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

There are no automated tests apart from Proctor's specifications ([Proctor](#proctor)).

```sh
npm run check   # type checks, the page's module rules, and its form, request and inline-code checks
npm run build
proctor run     # Proctor's specifications of the page's server and the page
```

Then try the change against an engine, with `npm start` and `SF_ENGINE_DIR`, or `npm run dev` beside the engine's `make dev`. The page's rules (module layout, stylesheets, forms, accessibility) are in [`.claude/rules/web-page.md`](../.claude/rules/web-page.md), and its time budgets in [`.claude/rules/performance-budgets.md`](../.claude/rules/performance-budgets.md).

`scripts/check.sh` runs the repository's other checks, each by name, as CI does:

```sh
sh scripts/check.sh no-tests         # no test files, test folders, node:test imports or test frameworks
sh scripts/check.sh no-comments      # no comments or suppressions, and no file type the check can't read (needs Go)
sh scripts/check.sh go-lint          # golangci-lint on scripts/nocomments, with .golangci.yml (needs Docker)
sh scripts/check.sh files            # no file over 512 KiB, CRLF, conflict marker, case clash, or code naming a credential store or model key
sh scripts/check.sh review-workflow  # Claude's review workflow can only review
sh scripts/check.sh markdown         # markdownlint, with .markdownlint-cli2.jsonc (needs Docker)
sh scripts/check.sh links            # lychee, offline: links to files and headings resolve (needs Docker)
sh scripts/check.sh secrets          # gitleaks over the working tree (needs Docker)
sh scripts/check.sh spelling         # typos 1.52.0, which you install yourself
```

Turn on the Git hook once in each clone. It runs `sh scripts/check.sh no-comments` before every commit, and stops the commit when the check fails:

```sh
git config core.hooksPath scripts/hooks
```

CI runs `npm run check`, the build and a start of the server on Node.js 22.18.0 and 26.13.1; actionlint, zizmor, shellcheck, golangci-lint and the review-workflow check; the release files with a stand-in digest; the **Image** job; and **No tests**, **No comments**, **Files**, **Spelling**, **Markdown**, **Links** and **Secrets** (gitleaks over the whole history). Every one must pass before a pull request merges, and so must the **Proctor verdict** of the Proctor workflow, which runs on pull requests to `main` only ([Proctor](#proctor)).

Every pull request also gets:

- **Claude review** and **Claude approval** (`claude-code-review.yml`): Claude reviews the change against `CLAUDE.md` and `.claude/rules/`, comments on each problem, and approval fails until it approves. It can only read the pull request and comment, which `scripts/check-review-workflow.sh` checks.
- **Workflow guard** (`workflow-guard.yml`): a change to the files that define the checks (`.github/`, `scripts/`, `proctor/`, `package.json`, the lockfile, the TypeScript and lint configuration, `.golangci.yml` included) fails until the owner adds the `review-override` label after the latest push.
- **Linked issue** (`pull-requests.yml`): the description must close an issue, such as `Closes #12`.

Mentioning `@claude` in an issue or a pull request comment runs Claude on it (`claude.yml`).

## Proctor

[Proctor](https://github.com/bezmoradi/proctor) runs the YAML specifications under `proctor/` against the running page's server and the page in headless Chrome, and refuses a pass when a specification was weakened. They are the one exception to "no automated tests" in [`CLAUDE.md`](../CLAUDE.md). Install Proctor's 0.25 series (`proctor version`) and Google Chrome or Chromium, then from the repository root:

```sh
proctor validate            # every integrity check, without starting anything
proctor run                 # prepare, start, run every scenario, stop
proctor env up              # or keep an instance up while you work on the specifications:
proctor run --reuse-instance 1 --brief
proctor env down
proctor diff --base origin/main --working-tree --brief   # before a pull request that touches proctor/
```

`proctor/env/prepare.sh` runs `npm ci` when `node_modules` is missing and `npm run build`; `up.sh` starts, for each instance, three copies of the page's server from the working tree with `node server/start.ts`, two fake engines and a request sender, and writes the binding; `down.sh` stops them. `--instances 3` runs on three instances at once, on ports `2771<n>` to `2777<n>`. With `APP_IMAGE` set to an image built with `docker build --target runtime .` (and `APP_BUILT_DIGEST` to its ID), the scripts run the page's server from that image instead, the fake engines and the request sender in `node` containers, all on a Docker network of the instance's own: this is how CI runs it, and `APP_IMAGE=software-factory-client:local proctor run` tries it locally.

What it covers:

- `specs/server.yaml` (SRV-001 to SRV-012 and SRV-T01), the page's server's own rules over HTTP: the security headers, the 421 for another `Host` and the 400 for two, the 403s for another site's `Sec-Fetch-Site` and `Origin` (which the engine never sees), forwarding with the engine's `Host`, the browser's `Origin` and no proxy headers, the 502 with words when the engine doesn't answer, the guide from `docs.md`, the 403 for a settings save or a guide request without an `Origin`, a theme the page doesn't offer refused and not saved, settings saved at the same moment all kept, and a body sent in chunks reaching the engine as that request's body, whatever the method.
- `specs/page.yaml` (PAGE-001 to PAGE-005), journeys in the browser: the page signs in once, reads the event stream with its key and shows Welcome with no console error or failed request; an engine that refuses the page's address and an engine that's down each show the server's words under a heading of their own; **Guides and how-tos** opens the guide; and a theme picked in Settings is saved, so the server serves the page in it.

**The fake engine.** `proctor/environments/fake-engine.mjs` stands in for the engine. `proctor-sim` can't serve `/api/events`, a stream kept open, so it's a small Node.js server of our own: it issues a key at `/api/session` (or refuses it with 403 `origin`, with `FAKE_ENGINE_MODE=refuse`), streams `hello` and `halt` at `/api/events` to a key it issued, answers `/api/update` and the five reads the page makes on load (`/api/projects`, `/api/backup`, `/api/claude-login`, `/api/commit-identity`, `/api/limits`) in the shapes engine 0.3.0 gives with no project or session, answers `/api/probe` for the specifications, 401 to any key it didn't issue and 404 to the rest. It writes each request it gets as one JSON line, which Proctor's `custom` fake reads: the method and path, a few headers (`Host`, `Origin`, `Sec-Fetch-Site` and the proxy headers, never `Authorization`), the body, the status it answered and whether the key was one it issued. When the page starts calling another route on load, add it there with the shape the engine gives, or PAGE-001 fails on the failed request.

**The request sender.** `proctor/environments/request-sender.mjs` sends the page's server what Proctor's `http` driver can't: a body in chunks on any method, a header given twice, and several requests at the same moment. A specification posts them to `/send` as `{ requests: [{ method, path, headers, text }] }`; it holds back the last byte of every body until the rest of them all is sent, and answers each request's status and body in the same order.

**In CI** (`.github/workflows/proctor.yml`, on pull requests to `main` only; pushes to `main` and the release don't run it):

- **Proctor approval** counts the protected changes (everything under `proctor/` and `.github/`) from the commits alone and decides whether the owner approved them: by review, or by the `review-override` label added by `bezmoradi` after the latest push, since the owner can't approve their own pull request.
- **Proctor build** builds the image (`docker build --target runtime .`) from the tested commit in a job of its own, and passes it and its ID on.
- **Proctor run** runs `proctor run --authoritative --github-event`: Proctor reads the GitHub event before anything from the pull request runs, verifies the job's OIDC token, and starts the environment with the **base** commit's `proctor/env/` scripts, or the pull request's own only with `--approved-head` once the owner approved it. The scripts start the pull request's code only as that image, in containers with every capability dropped, a read-only root, `no-new-privileges`, no Docker socket and only the variables the scripts give them, on a network of their own; they never run `npm` or `node` from the pull request on the job's host. The fake engines and the request sender are the base commit's scripts in the pinned `node` image, and each fake engine writes its record through a folder mounted into its own container only, so the page's server can't write a record. The job's tokens and the OIDC token stay with Proctor, which passes the scripts only `PATH`, `HOME`, `TMPDIR`, the user and locale variables, Docker's own variables, and `APP_IMAGE` and `APP_BUILT_DIGEST`. What still runs from the pull request on the host is the page's JavaScript inside Proctor's headless Chrome, which can load only the page's own address.
- **Proctor verdict**, the check to require, passes only for a passing authoritative report of this commit and run.

A change to `proctor/` or `.github/` needs the owner's approval, or the `review-override` label after its latest push; `.github/CODEOWNERS` names the owner for both. The first pull request that adds the suite fails its verdict, since its base has no CODEOWNERS or environment yet ([Proctor's first pull request](https://github.com/bezmoradi/proctor/blob/v0.25.0/docs/guides/ci-github.md#first-pull-request)); require **Proctor verdict** only after it merges.

Never weaken a specification to make a run pass: no removed or loosened assertion, no new waiver without a true reason, no longer wait. A failure the agreed behavior doesn't explain is a bug in the page or its server. A change that alters that behavior on purpose changes the specifications in the same pull request, and says which and why.

## Build the image locally

`docker build --target runtime -t software-factory-client:local .` builds the page's image: it runs `npm run check` and `npm run build`, then keeps only `dist/`, `server/` and Node.js (without npm), and runs as the `node` user. `compose.yaml` names the release's image by a placeholder digest, which a release fills in. CI's **Image** job builds it on every pull request and fetches the page from it.

## How it fits together

- `server/start.ts` starts the engine: the release `engine.json` pins, whose `install.sh` it checks by SHA-256 before running it; or `make up` in `SF_ENGINE_DIR`; or none, with `SF_ENGINE_URL`, as in the container. It passes `SF_CLIENT_ORIGIN`, the page's address, which the engine accepts besides its own.
- `server/main.ts` serves the built page with a strict Content-Security-Policy, keeps the page's settings (`/api/prefs`, saved in `SF_CLIENT_STATE`, one save after another) and answers the user guide (`/api/docs`, from `docs.md`). It forwards every other `/api/…` request to the engine with the engine's `Host` and the browser's `Origin`, so the engine's own checks still apply, and it refuses any `Host` but its own, a request with two `Host` headers and any other site's `Origin`.
- It listens on `127.0.0.1`. In the container it listens on `0.0.0.0` (`SF_CLIENT_LISTEN`), which Compose publishes on `127.0.0.1` only, and reaches the engine at `engine-page:8080` on the engine's network (`SF_ENGINE_DIAL`) while it still sends the `Host` the engine answers at, so the engine needs no setting for it.
- `/api/prefs` and `/api/docs` refuse a request without the page's own `Origin`, which a browser always sends with a `POST`. On the other `/api/…` routes the server lets a missing `Origin` through, and the engine decides.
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
