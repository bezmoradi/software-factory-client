import { homedir } from 'node:os'
import { dirname, join } from 'node:path'
import { fileURLToPath } from 'node:url'

export const root = dirname(dirname(fileURLToPath(import.meta.url)))
const env = process.env

export function stop(message: string): never {
  console.error(`software-factory-client: ${message}`)
  process.exit(1)
}

export function say(message: string): void {
  console.log(`software-factory-client: ${message}`)
}

export function port(name: string, fallback: number): number {
  const v = env[name]
  if (v === undefined || v === '') return fallback
  const n = Number(v)
  if (!/^\d+$/.test(v) || n < 1 || n > 65535) stop(`${name} must be a port from 1 to 65535, got ${v}.`)
  return n
}

export function engineURL(): URL {
  const v = env.SF_ENGINE_URL
  if (v === undefined || v === '') return new URL(`http://127.0.0.1:${port('SF_PORT', 7799)}`)
  let u: URL
  try {
    u = new URL(v)
  } catch {
    stop(`SF_ENGINE_URL must be the engine's address, such as http://127.0.0.1:7799, got ${v}.`)
  }
  if (u.protocol !== 'http:' || u.hostname !== '127.0.0.1' || u.pathname !== '/' || u.search !== '' || u.hash !== '' || u.username !== '' || u.password !== '' || u.port === '') {
    stop(`SF_ENGINE_URL must be http://127.0.0.1:<port>, the address the engine answers at, got ${v}.`)
  }
  return u
}

export type Dial = { hostname: string, port: number }

export function engineDial(engine: URL): Dial {
  const v = env.SF_ENGINE_DIAL
  if (v === undefined || v === '') return { hostname: engine.hostname, port: Number(engine.port) }
  const m = /^([a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?):(\d+)$/.exec(v)
  const n = m ? Number(m[2]) : 0
  if (!m || n < 1 || n > 65535) stop(`SF_ENGINE_DIAL must be a container name and port, such as engine-page:8080, got ${v}.`)
  return { hostname: m[1]!, port: n }
}

export function listenAddress(): string {
  const v = env.SF_CLIENT_LISTEN
  if (v === undefined || v === '' || v === '127.0.0.1') return '127.0.0.1'
  if (v === '0.0.0.0') return v
  stop(`SF_CLIENT_LISTEN must be 127.0.0.1 or, inside a container, 0.0.0.0, got ${v}.`)
}

export function clientPort(): number {
  return port('SF_CLIENT_PORT', 7790)
}

export function stateDir(): string {
  return env.SF_CLIENT_STATE || join(env.XDG_CONFIG_HOME || join(homedir(), '.config'), 'software-factory-client')
}
