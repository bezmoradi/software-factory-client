import { spawn } from 'node:child_process'
import { createHash } from 'node:crypto'
import { mkdtemp, readFile, rm, writeFile } from 'node:fs/promises'
import { homedir, platform, tmpdir } from 'node:os'
import { isAbsolute, join } from 'node:path'
import { clientPort as portOfClient, engineDial, engineURL, listenAddress, root, say, stateDir as stateOf, stop } from './config.ts'
import { serve } from './main.ts'

type Pin = { version: string, installSha256: string }

const env = process.env

function run(command: string, args: string[], cwd: string, extra: Record<string, string>): Promise<void> {
  return new Promise((resolve, reject) => {
    const child = spawn(command, args, { cwd, stdio: 'inherit', env: { ...env, ...extra } })
    child.on('error', reject)
    child.on('exit', code => code === 0 ? resolve() : reject(new Error(`${command} ${args.join(' ')} exited with ${code}`)))
  })
}

async function startFromCheckout(dir: string, origin: string): Promise<void> {
  if (!isAbsolute(dir)) stop(`SF_ENGINE_DIR must be an absolute path, got ${dir}.`)
  say(`Starting the engine from ${dir} with make up.`)
  await run('make', ['up'], dir, { SF_CLIENT_ORIGIN: origin })
}

async function startRelease(origin: string): Promise<void> {
  const pin = JSON.parse(await readFile(join(root, 'engine.json'), 'utf8')) as Pin
  if (!/^\d+\.\d+\.\d+$/.test(pin.version) || !/^[0-9a-f]{64}$/.test(pin.installSha256)) {
    stop('engine.json pins no engine release: it needs a version such as 0.3.0 and the SHA-256 of that release\'s install.sh. Set SF_ENGINE_DIR to an engine checkout, or SF_ENGINE_URL to a running engine started with SF_CLIENT_ORIGIN.')
  }
  const url = `https://github.com/bezmoradi/software-factory/releases/download/v${pin.version}/install.sh`
  say(`Downloading the engine's install script for ${pin.version}.`)
  const res = await fetch(url, { redirect: 'follow' })
  if (!res.ok) stop(`${url} answered ${res.status}.`)
  const body = Buffer.from(await res.arrayBuffer())
  const sum = createHash('sha256').update(body).digest('hex')
  if (sum !== pin.installSha256) stop(`the install script's SHA-256 is ${sum}, not the ${pin.installSha256} engine.json pins, so it wasn't run.`)
  const dir = await mkdtemp(join(tmpdir(), 'sf-client-'))
  try {
    await writeFile(join(dir, 'install.sh'), body, { mode: 0o600 })
    await run('sh', [join(dir, 'install.sh')], homedir(), { SF_CLIENT_ORIGIN: origin })
  } finally {
    await rm(dir, { recursive: true, force: true })
  }
}

function open(url: string): void {
  const command = platform() === 'darwin' ? 'open' : platform() === 'linux' ? 'xdg-open' : ''
  if (!command || env.SF_CLIENT_OPEN === '0') return
  const child = spawn(command, [url], { stdio: 'ignore', detached: true })
  child.on('error', () => undefined)
  child.unref()
}

const clientPort = portOfClient()
const origin = `http://127.0.0.1:${clientPort}`
const engine = engineURL()
const stateDir = stateOf()

try {
  if (env.SF_ENGINE_URL) say(`Using the engine at ${engine.origin}; it must trust ${origin}, which it does by default for http://127.0.0.1:7790 and otherwise only when started with SF_CLIENT_ORIGIN=${origin}.`)
  else if (env.SF_ENGINE_DIR) await startFromCheckout(env.SF_ENGINE_DIR, origin)
  else await startRelease(origin)
} catch (err) {
  stop(`the engine didn't start: ${err instanceof Error ? err.message : String(err)}`)
}

try {
  await serve({ port: clientPort, engine, dial: engineDial(engine), listen: listenAddress(), dist: join(root, 'dist'), stateDir })
} catch (err) {
  stop(`the page's server didn't start on ${origin}: ${err instanceof Error ? err.message : String(err)}. Set SF_CLIENT_PORT to another port.`)
}
say(`Software Factory's page is at ${origin}, talking to the engine at ${engine.origin}. Ctrl-C stops the page; the engine keeps running.`)
open(origin)
