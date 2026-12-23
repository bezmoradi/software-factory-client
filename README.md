<h1 align="center">⚙️ Engineered, Not Vibe Coded</h1>

<p align="center">
  <img src="https://img.shields.io/badge/Engineered-not%20vibe%20coded-blue?style=for-the-badge" alt="Engineered, not vibe coded">
</p>

## #1 STOP VIBE CODING <img src="https://img.shields.io/badge/Merged-8957e5?style=flat-square&logo=git&logoColor=white" alt="Merged">

```diff
- vibe coded: shipped because it compiled
+ engineered: designed, reviewed, documented
```

<sub>✅ Approved by human reviewers · All checks passed</sub>

# Software Factory

Software Factory runs Claude Code in sandboxed containers on your own computer, one container per session, and lets you follow and steer every session from one page in your browser. The agents can't reach your git host: only the engine pushes their work, to a branch of its own, after independent reviewers have passed that exact commit.

This repository is the page and the small server that serves it. The [engine](https://github.com/bezmoradi/software-factory) is a separate project that serves only an HTTP API, and installing this one installs both.

- Every session runs in a container of its own, with its own clone, worktree and branch `sf/<id>`; nothing on your disk is mounted into it.
- The agents reach the internet only through a proxy that allows their model APIs and always refuses git hosts.
- Reviewers run in short-lived containers the agents can't reach, on a read-only copy of the commit, with [knackpack](https://github.com/bezmoradi/knackpack)'s reviewers.
- A push goes only to the session's own branch, never forced and never to the main branch, and every push request is audited.
- Permission requests, questions and plans wait on the page as cards for your answer.
- Software Factory never reads, stores or passes on an agent's sign-in: you sign each agent in with its vendor's own login.

## Install

With Docker Engine 28 or later and Docker Compose 2.24.4 or later, on an `amd64` or `arm64` computer:

```sh
curl -fsSL https://github.com/bezmoradi/software-factory-client/releases/latest/download/install.sh | sh
```

The script checks Docker and Compose, installs the engine release this client pins and then the page, checks every download against the SHA-256 written into it, and opens <http://127.0.0.1:7790>. Run it again to update. [Installation](docs/guides/install.md) covers installing somewhere else, checking the script before it runs, running from a clone with Node.js, and removing it.

## Quick start

1. Open <http://127.0.0.1:7790> and wait a few minutes while the engine downloads the agents.
2. Sign the reviewers in, and set the Git name and email agents commit with (Settings, the gear).
3. Under **Projects**, save a token for your git host, enter the repository's `https://` address and press **Add repository**.
4. Press **New session** on the project's row, then **Start**, and sign the session's agent in when the page asks.
5. Write what you want built, and answer the agent's cards.
6. Press **Review**, then **Push**, and get the work with `git fetch origin sf/<id>`.

[Get started](docs.md#get-started) in the guide walks through each step.

## Documentation

[docs/README.md](docs/README.md) lists every page:

- [Installation](docs/guides/install.md): install, install somewhere else, update, check the script first, run from a clone, and remove.
- [Settings](docs/reference/settings.md): every environment variable the page's server and its install script read.
- [The guide](docs.md): using Software Factory, from projects and sessions to reviews, pushes and maintenance. The page shows it too, under **Docs**.
- [Development](docs/development.md): build from source, check a change, build the image, and release.

## Contributing

We accept issues, not pull requests. Report a bug or suggest an idea or an improvement in an issue, and we analyze it and make the change ourselves: [CONTRIBUTING.md](CONTRIBUTING.md) says how.

## Author

This project is maintained by [Bez Moradi](https://github.com/bezmoradi).

## License

[MIT](LICENSE). The page's icons are [Codicons](https://github.com/microsoft/vscode-codicons) from VS Code, © Microsoft Corporation, used under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Its eight themes take their colors from these VS Code themes, adjusted for WCAG AA contrast: [Solarized](https://ethanschoonover.com/solarized/) Dark and Light, VS Code's own Dark Modern and Light Modern ([microsoft/vscode](https://github.com/microsoft/vscode)), GitHub Dark Default and GitHub Light Default ([primer/github-vscode-theme](https://github.com/primer/github-vscode-theme)), [One Dark Pro](https://github.com/Binaryify/OneDark-Pro) and [Dracula](https://draculatheme.com).
