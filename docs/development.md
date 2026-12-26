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

There are no automated tests apart from Proctor's specifications ([Proctor](#proctor)). One command runs every check CI runs:

```sh
sh scripts/verify.sh
```

It goes on after a failure and ends with one line for each check: `PASS`, `FAIL` with the command that repeats it, or `NOT RUN` with what is missing. It exits 0 only when every check ran and passed. It needs Docker with Buildx and QEMU for the other processor's image, Go, `jq`, the Proctor series `proctor/proctor.yaml` names with Chrome or Chromium, port 7790 free, and both Node.js versions below, each in a folder on `PATH` or installed with nvm.

While you work, run only what your change touches:

```sh
npm run check                         # type checks, and the page's form, request and inline-code checks
npm run build
sh scripts/check-arch.sh              # the page's import rules, in .dependency-cruiser.json
proctor run                           # Proctor's specifications of the page's server and the page
```

Then try the change against an engine, with `npm start` and `SF_ENGINE_DIR`, or `npm run dev` beside the engine's `make dev`. The page's rules (module layout, stylesheets, forms, accessibility) are in [`.claude/rules/web-page.md`](../.claude/rules/web-page.md), and its time budgets in [`.claude/rules/performance-budgets.md`](../.claude/rules/performance-budgets.md).

CI (`.github/workflows/ci.yml`) runs on pull requests, on `main` and every Monday. Each job calls a script you can run yourself:

| Job | Runs |
|---|---|
| `Static checks` | `scripts/lint.sh` with each name in the next table but `go`; a failed step doesn't hide the ones after it |
| `Go` | `scripts/check-go.sh modules` (build, vet, `go mod tidy`, gofmt and `go fix`) and `scripts/lint.sh go`, for `scripts/nocomments` |
| `Node` | `scripts/check-node.sh shipped`, then `oldest`: install, `npm run check`, `npm run build`, and a start of the server that answers requests. The shipped version is the Dockerfile's, the oldest is the first one `engines` in `package.json` allows |
| `Architecture` | `scripts/check-arch.sh` |
| `Build (ubuntu-24.04)` | `scripts/check-image.sh rehearse linux/amd64 <image>`, which builds the image as a release does, starts it and asks it for the page, then `scripts/check-proctor.sh run <image>`, Proctor's specifications in local mode against that image |
| `Cross-builds` | `scripts/check-image.sh rehearse linux/arm64 <image>` |
| `Release archives` | `scripts/check-release.sh`: the install template refuses to run, and the release's files pass with a stand-in digest |
| `Vulnerabilities` | `scripts/check-node.sh vulnerabilities` (`npm audit`) and `scripts/check-go.sh vulnerabilities` (govulncheck) |

`scripts/lint.sh` holds the linters' versions and runs one check by name:

| Name | Checks |
|---|---|
| `tests` | no test files, test folders, `node:test` imports or test frameworks |
| `files` | no file over 512 KiB, CRLF, conflict marker, case clash, unusual character in a path, `.npmrc` or `npm-shrinkwrap.json`, and no code that names a credential store or a model key |
| `spelling` | typos, with `.typos.toml` |
| `actionlint`, `zizmor` | the workflows; zizmor's online audits need `GH_TOKEN` |
| `shell` | shellcheck on every `*.sh` file and Git hook |
| `markdown` | markdownlint, with `.markdownlint-cli2.jsonc` |
| `links` | lychee, offline: links to files and headings resolve |
| `secrets` | gitleaks over the whole history |
| `comments` | no comments or suppressions, and no file type the check can't read |
| `required-checks` | every job that runs on pull requests is required in `.github/rulesets/main.json`, and none can be skipped, left out by a filter or confused with another; every required check has a job. It reads the workflows with yq |
| `specifications` | no step of a Proctor specification acts on a page that may not be connected yet, and none looks only once for something that must not happen ([why](#a-pass-on-a-fast-machine)); it reads them with yq |
| `go` | golangci-lint on `scripts/nocomments`, with `.golangci.yml` |

Each tool reads only the configuration named here. Files that would change a check from elsewhere, such as a `.shellcheckrc` or a `.markdownlint.json` in a folder, have no effect.

Turn on the Git hook once in each clone. Before every commit it looks for comments in the files as they are staged, and stops the commit when it finds one:

```sh
git config core.hooksPath .githooks
```

`.github/rulesets/main.json` is the ruleset on `main`: every check a pull request reports is required, the branch must be up to date, and only a squash merge is allowed, with no bypass. `tags.json` lets only the repository's admin role create, move or delete a release tag. Change a ruleset on GitHub and here together.

Every pull request also gets:

- **Workflow guard** (`workflow-guard.yml`): a change to the files that define the checks (`.github/`, `.githooks/`, `scripts/`, `proctor/`, `package.json`, the lockfile, the TypeScript and lint configuration, `.golangci.yml` included, and, in any folder, a file that could switch a check off: `.gitattributes`, `.gitleaksignore`, `.lycheeignore`, `.npmrc` or `npm-shrinkwrap.json`) fails until the owner adds the `review-override` label after the latest push.
- **Linked issue** (`pull-requests.yml`): the description must close an issue, such as `Closes #12`.
- **Breaking label** (`pull-requests.yml`): the pull request carries exactly one of `breaking` and `not-breaking`. It is breaking when a person who installed the page must do something after updating for the page or its settings to keep working, such as setting a renamed variable, saving their settings again or updating Docker. Dependabot's pull requests count as `not-breaking`. A patch release refuses a pull request that is labelled `breaking` or has neither label.

One zizmor warning, `dangerous-triggers`, is switched off for two files, in `.github/zizmor.yml`. It warns about a workflow's trigger, whatever the workflow does with it:

- `claude-code-review.yml` needs `issue_comment`, so that a comment can start a review. That is dangerous when anyone's comment can start a run. Here only the owner's can, a fork's pull request is refused before its code is checked out, and the job that runs a branch's code has a token that can only read.
- `workflow-guard.yml` needs `pull_request_target`, so that a pull request can't edit the guard that judges it. That is dangerous when a workflow runs the pull request's code. The guard runs none: it reads the list of changed files and the labels.

The warning stays on for every other file.

## Claude review

The owner starts a review with a new comment on a pull request that begins with `@claude review`. The rest of the comment tells the reviewer what the change is for and where the risk is:

```text
@claude review
This changes how settings are saved. Look hardest at two saves at the same moment.
```

`.github/workflows/claude-code-review.yml` then has Claude review the pull request's newest commit by [`.github/claude-review.md`](../.github/claude-review.md), and posts the report as a comment that names the commit, the minutes and the cost.

- Nothing else starts one: not a push, a comment by someone else, an edited comment or a comment on an issue. A later push needs a new comment.
- Asking blocks the merge at once, with a review that requests changes. Only a `pass` for the pull request's latest commit opens it again. After `block`, `unsure` or a review that failed, it stays blocked until another review passes or the owner dismisses the block by hand.
- A push after a `pass` isn't blocked until the owner asks again.
- It isn't a required check. Without a review nothing is blocked, and no other check waits for one.
- A review that fails, is cancelled or ends without a verdict posts an ordinary comment saying that Claude did not review the commit.
- The job that runs the branch's code has a token that can only read. The job that blocks the merge and the one that posts the report run none of that code, and can write only to pull requests.
- The reviewer's commands run in a sandbox that limits the folders they can write and the sites they can reach. The reviewer works in a copy of the checkout under `/tmp`.
- The reviewer can't use Docker or Chrome, so the image and Proctor's specifications are checked by CI alone.
- GitHub takes the workflow and the instructions from `main`, so a pull request can't change either for its own review, and a change can be tried only after it is merged.

## Proctor

[Proctor](https://github.com/bezmoradi/proctor) runs the YAML specifications under `proctor/` against the running page's server and the page in headless Chrome, and refuses a pass when a specification was weakened. They are the one exception to "no automated tests" in [`CLAUDE.md`](../CLAUDE.md). Install Proctor's 0.28 series (`proctor version`) and Google Chrome or Chromium, then from the repository root:

```sh
proctor validate            # every integrity check, without starting anything
proctor run                 # prepare, start, run every scenario, stop
proctor env up              # or keep an instance up while you work on the specifications:
proctor run --reuse-instance 1 --brief
proctor env down
proctor diff --base origin/main --working-tree --brief   # before a pull request that touches proctor/
```

`proctor/env/prepare.sh` runs `npm ci` when `node_modules` is missing and `npm run build`; `up.sh` starts, for each instance, three copies of the page's server from the working tree with `node server/start.ts`, two fake engines and a request sender, and writes the binding; `down.sh` stops them. `--instances 3` runs on three instances at once, on ports `2771<n>` to `2777<n>`. With `APP_IMAGE` set to an image built with `docker build --target runtime .` (and `APP_BUILT_DIGEST` to its ID), the scripts run the page's server from that image instead, the fake engines and the request sender in `node` containers, all on a Docker network of the instance's own: this is how CI runs it. [Run the suite as the pipeline does](#run-the-suite-as-the-pipeline-does) has the command.

What it covers:

- `specs/server.yaml` (SRV-001 to SRV-012 and SRV-T01), the page's server's own rules over HTTP: the security headers, the 421 for another `Host` and the 400 for two, the 403s for another site's `Sec-Fetch-Site` and `Origin` (which the engine never sees), forwarding with the engine's `Host`, the browser's `Origin` and no proxy headers, the 502 with words when the engine doesn't answer, the guide from `docs.md`, the 403 for a settings save or a guide request without an `Origin`, a theme the page doesn't offer refused and not saved, settings saved at the same moment all kept, and a body sent in chunks reaching the engine as that request's body, whatever the method.
- `specs/page.yaml` (PAGE-001 to PAGE-005), journeys in the browser: the page signs in once, reads the event stream with its key and shows Welcome with no console error or failed request; an engine that refuses the page's address and an engine that's down each show the server's words under a heading of their own; **Guides and how-tos** opens the guide; and a theme picked in Settings is saved, so the server serves the page in it.

### A pass on a fast machine

A specification can pass on one machine and fail on another, or miss a bug, when it depends on timing. `scripts/lint.sh specifications` checks the first two rules for the browser and fake-engine steps; the others are for whoever writes a specification:

- **Act on the page only once it is connected.** Before the first click, a `ready` step waits until the page has put `hidden` on its "Disconnected" label (`#state`), which it does only when the engine's event stream is open.
- **Watch for what must not happen; don't look once.** First wait for a sign that the moment has passed, then use `consistently`. "Never reaches the engine" sends a second call the engine must get, waits for that one, and then watches for the first. `excludes` on a page read back after a refused save needs `consistently` too, which the check doesn't look for.
- **Wait with `eventually`, never for a fixed time.** No specification uses `wait`.
- **Don't measure time or processor use.** No specification does. The [time budgets](../.claude/rules/performance-budgets.md) are measured by hand.

`eventually` and `consistently` read less often on a slow machine. The JSON report (`--report`) counts the reads it left out as `samples_skipped`, and the terminal doesn't show them.

### Run the suite as the pipeline does

```sh
sh scripts/check-proctor.sh rehearse
```

It builds the image from the commit you have checked out, and runs the suite against it with `proctor run --authoritative --rehearse`, compared with `origin/main`. It refuses uncommitted changes, since the pipeline tests a commit, and treats the commit's changes to protected files as approved. A plain `proctor run` differs from the pipeline's run in these ways:

| | `proctor run` | The pipeline | `rehearse` |
|---|---|---|---|
| Page's server | from the working tree | from the image, read-only, without capabilities | as the pipeline |
| Node.js | the one on `PATH` | the Dockerfile's; the fake engine's and the request sender's is pinned in `proctor/env/tools.sh` | as the pipeline |
| Development packages | what `node_modules` holds, even if the lockfile has changed | a fresh `npm ci` | as the pipeline |
| Route to the engine | `127.0.0.1` | another container, through `SF_ENGINE_DIAL` | as the pipeline |
| Settings folder | on disk, in the instance's folder | in memory (`tmpfs`) | as the pipeline |
| Environment scripts | the working tree's | the base commit's, or the pull request's once approved | the checked-out commit's |
| Processor and system | yours | linux/amd64 | yours, with the containers on Linux |
| Chrome | yours | the runner's | yours |
| GitHub's identity token and CODEOWNERS check | not checked | checked | skipped, and listed as `SKIPPED` |

The last three can't be removed on a developer's machine. The pipeline is where they are checked.

### The suite's own servers

**The fake engine.** `proctor/environments/fake-engine.mjs` stands in for the engine. `proctor-sim` can't serve `/api/events`, a stream kept open, so it's a small Node.js server of our own: it issues a key at `/api/session` (or refuses it with 403 `origin`, with `FAKE_ENGINE_MODE=refuse`), streams `hello` and `halt` at `/api/events` to a key it issued, answers `/api/update` and the five reads the page makes on load (`/api/projects`, `/api/backup`, `/api/claude-login`, `/api/commit-identity`, `/api/limits`) in the shapes engine 0.3.0 gives with no project or session, answers `/api/probe` for the specifications, 401 to any key it didn't issue and 404 to the rest. It writes each request it gets as one JSON line, which Proctor's `custom` fake reads: the method and path, a few headers (`Host`, `Origin`, `Sec-Fetch-Site` and the proxy headers, never `Authorization`), the body, the status it answered and whether the key was one it issued. When the page starts calling another route on load, add it there with the shape the engine gives, or PAGE-001 fails on the failed request.

**The request sender.** `proctor/environments/request-sender.mjs` sends the page's server what Proctor's `http` driver can't: a body in chunks on any method, a header given twice, and several requests at the same moment. A specification posts them to `/send` as `{ requests: [{ method, path, headers, text }] }`; it holds back the last byte of every body until the rest of them all is sent, and answers each request's status and body in the same order.

### In CI

`Build (ubuntu-24.04)` runs the specifications in local mode on every pull request, on `main` and weekly ([Check a change](#check-a-change)). `.github/workflows/proctor.yml` runs them in authoritative mode, on pull requests to `main` only:

- **`approval`** counts the protected changes (everything under `proctor/` and `.github/`) from the commits alone and decides whether the owner approved them: by review, or by the `review-override` label added by `bezmoradi` after the latest push, since the owner can't approve their own pull request.
- **`build`** builds the image (`docker build --target runtime .`) from the tested commit in a job of its own, and passes it and its ID on.
- **`verify`** runs `proctor run --authoritative --github-event`: Proctor reads the GitHub event before anything from the pull request runs, verifies the job's OIDC token, and starts the environment with the **base** commit's `proctor/env/` scripts, or the pull request's own only with `--approved-head` once the owner approved it. The scripts start the pull request's code only as that image, in containers with every capability dropped, a read-only root, `no-new-privileges`, no Docker socket and only the variables the scripts give them, on a network of their own; they never run `npm` or `node` from the pull request on the job's host. The fake engines and the request sender are the base commit's scripts in the pinned `node` image, and each fake engine writes its record through a folder mounted into its own container only, so the page's server can't write a record. The job's tokens and the OIDC token stay with Proctor, which passes the scripts only `PATH`, `HOME`, `TMPDIR`, the user and locale variables, Docker's own variables, and `APP_IMAGE` and `APP_BUILT_DIGEST`. What still runs from the pull request on the host is the page's JavaScript inside Proctor's headless Chrome, which can load only the page's own address.
- **`verdict`** passes only for a passing authoritative report of this commit and run.

A change to `proctor/` or `.github/` needs the owner's approval, or the `review-override` label after its latest push; `.github/CODEOWNERS` names the owner for both. The first pull request that adds the suite fails its verdict, since its base has no CODEOWNERS or environment yet ([Proctor's first pull request](https://github.com/bezmoradi/proctor/blob/v0.25.0/docs/guides/ci-github.md#first-pull-request)).

Never weaken a specification to make a run pass: no removed or loosened assertion, no new waiver without a true reason, no longer wait. A failure the agreed behavior doesn't explain is a bug in the page or its server. A change that alters that behavior on purpose changes the specifications in the same pull request, and says which and why.

## Build the image locally

`docker build --target runtime -t software-factory-client:local .` builds the page's image: it runs `npm run check` and `npm run build`, then keeps only `dist/`, `server/` and Node.js (without npm), and runs as the `node` user. `compose.yaml` names the release's image by a placeholder digest, which a release fills in. `sh scripts/check-image.sh rehearse linux/amd64 software-factory-client:local` (or `linux/arm64`) builds it as a release does and starts it with the release's limits.

A machine runs images only for its own processor. To build and start the other platform's too, run `sh scripts/check-image.sh setup` once, as CI and the release do: it registers QEMU, which needs a privileged container, and creates the pinned builder. It prints the `BUILDX_BUILDER` line that makes Docker use that builder. `docker buildx rm software-factory-client` removes the builder, and a restart of the machine removes QEMU.

## How it fits together

- `server/start.ts` starts the engine: the release `engine.json` pins, whose `install.sh` it checks by SHA-256 before running it; or `make up` in `SF_ENGINE_DIR`; or none, with `SF_ENGINE_URL`, as in the container. It passes `SF_CLIENT_ORIGIN`, the page's address, which the engine accepts besides its own.
- `server/main.ts` serves the built page with a strict Content-Security-Policy, keeps the page's settings (`/api/prefs`, saved in `SF_CLIENT_STATE`, one save after another) and answers the user guide (`/api/docs`, from `docs.md`). It forwards every other `/api/…` request to the engine with the engine's `Host` and the browser's `Origin`, so the engine's own checks still apply, and it refuses any `Host` but its own, a request with two `Host` headers and any other site's `Origin`.
- It listens on `127.0.0.1`. In the container it listens on `0.0.0.0` (`SF_CLIENT_LISTEN`), which Compose publishes on `127.0.0.1` only, and reaches the engine at `engine-page:8080` on the engine's network (`SF_ENGINE_DIAL`) while it still sends the `Host` the engine answers at, so the engine needs no setting for it.
- `/api/prefs` and `/api/docs` refuse a request without the page's own `Origin`, which a browser always sends with a `POST`. On the other `/api/…` routes the server lets a missing `Origin` through, and the engine decides.
- `/api/prefs` and `/api/docs` don't need the engine's page key: the server can't check it, and they hold only the theme, text size, bar side and key setting, and a public guide.

## Releasing

A release publishes the page's image and an `install.sh` that installs the engine release `engine.json` pins and then the page. Set `version` in `package.json`, merge it, tag that commit on `main` with `v` and the version, push the tag, and approve the `release` deployment.

`.github/workflows/release.yml` then, like the engine's: stops a patch release, one that changes only the version's last number, when a pull request merged since the series began, at `vMAJOR.MINOR.0`, is breaking, has no label or can't be found (`scripts/check-patch-release.sh`); waits for CI on the push of the tagged commit to `main` and stops unless it passed (`scripts/require-ci.sh`); refuses a run the owner didn't start, a commit not on `main`, a tag that isn't `v` plus `package.json`'s version, a version with a leading zero in a number, such as `0.01.0`, or a version already published; builds the image for linux/amd64 and linux/arm64 with no cache and pushes it by digest only; starts it on both and asks it for the page, with the script CI's rehearsal uses (`scripts/check-image.sh`); writes `compose.yaml` with the digest and `install.sh` with the versions and SHA-256 sums (`scripts/release-files.sh`, which also refuses a `compose.yaml` that isn't one read-only `client` service on that digest, on `127.0.0.1` and the engine's network); signs the image with cosign, attests the image and both files, tags the image with the version, attests an SPDX SBOM per platform, and creates the GitHub release with both files.

Pin a new engine release in `engine.json` (its version and the SHA-256 of its `install.sh`, checked with `gh attestation verify`) before releasing a client that needs it.

Dependabot moves the actions, the npm packages and the Dockerfile's image. It can't read these pins, so move them by hand before a release:

- the linters in `scripts/lint.sh`, and govulncheck in `scripts/check-go.sh`
- Go in `scripts/nocomments/go.mod`
- Compose, cosign and Syft in `.github/workflows/release.yml`
- the QEMU and BuildKit images in `scripts/check-image.sh`
- the fake engine's Node.js image in `proctor/env/tools.sh`

What the owner sets on GitHub, once:

1. The environment `release` (Settings, Environments): the owner as its required reviewer, and deployments limited to tags matching `v*`.
2. The rulesets in `.github/rulesets/`, and squash as the only merge method (Settings, General, Pull Requests).
3. After the first release: make the package `software-factory-client` public in its package settings, since GHCR makes a new package private and the install pulls anonymously.
4. Immutable releases (Settings, General, Releases), so a published release's files and tag can't be replaced.
