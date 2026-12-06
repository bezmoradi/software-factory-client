# Settings

The page's server and its install script read these environment variables. The engine's own settings are in [Configuration](../../docs.md#configuration) in the guide.

| Variable | Default | Read by | Purpose |
|---|---|---|---|
| `SF_CLIENT_PORT` | `7790` | install script, `npm start`, container | The page's port on `127.0.0.1`. The engine is started to trust `http://127.0.0.1:<port>` |
| `SF_CLIENT_HOME` | `~/software-factory-client` | install script | Where the page's `compose.yaml` is kept. Can't be a git clone |
| `SF_CLIENT_OPEN` | empty | install script, `npm start` | `0` doesn't open the browser |
| `SF_CLIENT_STATE` | `~/.config/software-factory-client`, `/state` in the container | `npm start`, container | Where the page's theme, text size, bar side and keys setting are saved |
| `SF_ENGINE_DIR` | empty | `npm start` | An engine checkout to start with `make up`, in place of the pinned release |
| `SF_ENGINE_URL` | `http://127.0.0.1:<SF_PORT>` | `npm start`, container | The address the engine answers at. Set, `npm start` starts no engine; the engine must trust the page's address (`SF_CLIENT_ORIGIN`) |
| `SF_ENGINE_DIAL` | the host and port of `SF_ENGINE_URL` | container | Where the server connects to the engine, `engine-page:8080` in the container, while it still sends the `Host` of `SF_ENGINE_URL` |
| `SF_CLIENT_LISTEN` | `127.0.0.1` | container | The address the server listens on: `127.0.0.1`, or `0.0.0.0` only inside the container, which Compose publishes on `127.0.0.1` |
| `SF_HOME`, `SF_PORT` and the engine's others | | install script, passed on | The engine's install folder, port and settings |
