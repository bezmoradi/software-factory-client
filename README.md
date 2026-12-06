# Software Factory client

The page of [Software Factory](https://github.com/bezmoradi/software-factory), and the small Node.js server that serves it. Software Factory runs Claude Code in sandboxed containers on your own computer, one container per session, and lets you follow and steer every session from this page. Its engine is a separate project that serves only an HTTP API; this repository is what you install, and it starts the engine for you.

## Install

With Docker Engine 28 or later and Docker Compose 2.24.4 or later:

```bash
curl -fsSL https://github.com/bezmoradi/software-factory-client/releases/latest/download/install.sh | sh
```

It installs the engine and the page, and opens <http://127.0.0.1:7790>. [Install](docs/install.md) has what it does, how to check it, its settings, and how to run from a clone with Node.js.

## Develop

See [Development](docs/development.md).

## Docs

[docs.md](docs.md) is the full guide. The page shows it too: press **Docs** (the book icon) in the activity bar.

## License

[MIT](LICENSE). The page's icons are [Codicons](https://github.com/microsoft/vscode-codicons) from VS Code, © Microsoft Corporation, used under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Its eight themes take their colors from these VS Code themes, adjusted for WCAG AA contrast: [Solarized](https://ethanschoonover.com/solarized/) Dark and Light, VS Code's own Dark Modern and Light Modern ([microsoft/vscode](https://github.com/microsoft/vscode)), GitHub Dark Default and GitHub Light Default ([primer/github-vscode-theme](https://github.com/primer/github-vscode-theme)), [One Dark Pro](https://github.com/Binaryify/OneDark-Pro) and [Dracula](https://draculatheme.com).
