# Working on the Software Factory client

Instructions for every coding agent and contributor, whatever tool they use. This page holds what applies everywhere; read the pages under [Rule files](#rule-files) before you change what they cover.

## Rules

- **No comments and no lint or type suppressions, in code or configuration,** checked by `sh scripts/lint.sh comments` in CI and in the Git hook ([setup](docs/development.md#check-a-change)). It reads every file Git tracks and every new one that isn't ignored, and fails on a file type it doesn't know. Only lines something breaks without stay: a script's `#!` line and, in Go, `//go:build`, `//go:embed` and `go.mod`'s `// indirect`. A pinned action or image has no version comment. Fix a warning's cause; if no reasonable change satisfies it, ask the owner. Reason: the owner's choice, as in the engine, which has the same `scripts/nocomments/main.go`: change both together. Put an explanation in a name, a rule file in `docs/agents/`, or the change's description.
- **No automated tests, except Proctor's specifications under `proctor/`**, checked by `sh scripts/lint.sh tests`. Every change but one to Markdown keeps `proctor run` passing; never delete, loosen or waive a specification, an assertion or a wait to make a run pass, since a failure the agreed behavior doesn't explain is a bug in the page or its server ([Proctor](docs/development.md#proctor)). Check a change with `sh scripts/verify.sh`, which runs every check CI runs, and with a run against an engine (`npm start` with `SF_ENGINE_DIR`, or `npm run dev` beside the engine's `make dev`). A change to `proctor/` or to how the page starts also needs `sh scripts/check-proctor.sh rehearse`, the pipeline's own run. A check `verify.sh` reports as `NOT RUN` hasn't passed ([`docs/development.md`](docs/development.md#check-a-change)).
- **The page is only a presentation layer; the engine's API holds every rule** ([`web-page.md`](docs/agents/web-page.md)). The server in `server/` serves the page, keeps its settings and guide, and forwards `/api/…`; it decides nothing the engine decides.
- **The server has no runtime dependencies.** It runs on Node's own `node:http`, with Node's type stripping, so `npm start` runs `server/start.ts` directly. Development dependencies are pinned in `package-lock.json`, under licenses compatible with MIT.
- **No model credential passes through this repository's code.** The page passes what a person pastes to the engine, which hands it on as the engine's rules say; the server forwards it without reading or logging it.
- **The release installs the page as a container image** ([`docs/development.md`](docs/development.md#releasing)). A change to `Dockerfile`, `compose.yaml`, `scripts/install.sh`, `scripts/release-files.sh` or `.github/workflows/release.yml` is checked with `sh scripts/check-image.sh rehearse linux/amd64 <image>` (and `linux/arm64`), `sh scripts/check-release.sh`, and an install run against a running engine; `compose.yaml` keeps the placeholder digest, which only a release fills in.
- **Commit only when the owner asks.**

## Rule files

| Rule file | Read it before you change | Covers |
| --- | --- | --- |
| [`web-page.md`](docs/agents/web-page.md) | A `.ts` file at the root, in `components/` or `lib/`, `styles/`, `index.html`, `docs.md` or `.dependency-cruiser.json` | Where the page's modules live and how they're named and imported, the stylesheet layout the server reads, that the page is only a presentation layer, forms and dialogs, components, and the accessibility baseline (WCAG 2.2 AA) |
| [`performance-budgets.md`](docs/agents/performance-budgets.md) | A `.ts` file at the root, in `components/` or `lib/`, `styles/` or `index.html` | The page's three time budgets and how to measure them in the containerized Chromium |

## Git worktrees

A second checkout goes in `.worktrees/<name>`, which Git ignores, never in a folder outside the repository or one named after a tool. Remove it once its work is merged:

```sh
git worktree add .worktrees/<name> -b <branch>
git worktree remove .worktrees/<name>
```
