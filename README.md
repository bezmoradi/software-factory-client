# Software Factory client

The page of [Software Factory](https://github.com/bezmoradi/software-factory), and the small Node.js server that serves it. Software Factory runs Claude Code in sandboxed containers on your own computer, one container per session, and lets you follow and steer every session from this page. Its engine is a separate project that serves only an HTTP API; this repository is what you install, and it starts the engine for you.

## What you need

- Node.js 22.18 or later, and git.
- Everything the engine needs: Docker Engine 28 or later with Docker Compose 2.24.4 or later, an `amd64` or `arm64` computer, a Claude subscription or an Anthropic API key, and a git repository reachable over `https://` with a token to push. [What you need](docs.md#what-you-need) has the details.

## Install and run

```bash
git clone https://github.com/bezmoradi/software-factory-client.git
cd software-factory-client
npm ci
npm start
```

`npm start` builds the page, starts the engine, serves the page at <http://127.0.0.1:7790> and opens it. Ctrl-C stops the page's server and leaves the engine running.

`engine.json` pins the engine release it starts, 0.3.0: `npm start` downloads that release's `install.sh`, runs it only if its SHA-256 is the pinned one, and the engine keeps its files in `~/software-factory`. To start the engine from a checkout instead:

```bash
git clone https://github.com/bezmoradi/software-factory.git ../software-factory
SF_ENGINE_DIR="$(cd ../software-factory && pwd)" npm start
```

[Run it with Docker](docs.md#run-it-with-docker) covers the other ways to start, and the settings: `SF_CLIENT_PORT`, `SF_ENGINE_DIR`, `SF_ENGINE_URL`, `SF_CLIENT_STATE` and `SF_CLIENT_OPEN`.

## How it fits together

- `server/start.ts` starts the engine: the release `engine.json` pins, whose `install.sh` it checks by SHA-256 before running it; or `make up` in `SF_ENGINE_DIR`; or none, with `SF_ENGINE_URL`. It passes `SF_CLIENT_ORIGIN`, the page's address, which the engine accepts besides its own.
- `server/main.ts` listens on `127.0.0.1` only. It serves the built page with a strict Content-Security-Policy, keeps the page's settings (`/api/prefs`, saved in `SF_CLIENT_STATE`) and answers the user guide (`/api/docs`, from `docs.md`). It forwards every other `/api/…` request to the engine with the engine's `Host` and the browser's `Origin`, so the engine's own checks still apply, and it refuses any `Host` but its own and any other site's `Origin`.
- `/api/prefs` and `/api/docs` don't need the engine's page key: the server can't check it, and they hold only the theme, text size, bar side and key setting, and a public guide.

## Develop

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

The page's rules (module layout, stylesheets, forms, accessibility) are in [`.claude/rules/web-page.md`](.claude/rules/web-page.md), and its time budgets in [`.claude/rules/performance-budgets.md`](.claude/rules/performance-budgets.md).

## Docs

[docs.md](docs.md) is the full guide. The page shows it too: press **Docs** (the book icon) in the activity bar.

## License

[MIT](LICENSE). The page's icons are [Codicons](https://github.com/microsoft/vscode-codicons) from VS Code, © Microsoft Corporation, used under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Its eight themes take their colors from these VS Code themes, adjusted for WCAG AA contrast: [Solarized](https://ethanschoonover.com/solarized/) Dark and Light, VS Code's own Dark Modern and Light Modern ([microsoft/vscode](https://github.com/microsoft/vscode)), GitHub Dark Default and GitHub Light Default ([primer/github-vscode-theme](https://github.com/primer/github-vscode-theme)), [One Dark Pro](https://github.com/Binaryify/OneDark-Pro) and [Dracula](https://draculatheme.com).
