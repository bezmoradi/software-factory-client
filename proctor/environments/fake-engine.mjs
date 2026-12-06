import { createServer } from 'node:http'
import { appendFileSync } from 'node:fs'
import { randomBytes } from 'node:crypto'

const port = Number(process.env.FAKE_ENGINE_PORT)
const file = process.env.FAKE_ENGINE_FILE
const mode = process.env.FAKE_ENGINE_MODE
const listen = process.env.FAKE_ENGINE_LISTEN || '127.0.0.1'
if (!Number.isInteger(port) || !file || !['ok', 'refuse'].includes(mode) || !['127.0.0.1', '0.0.0.0'].includes(listen)) {
  console.error('fake-engine: set FAKE_ENGINE_PORT, FAKE_ENGINE_FILE, FAKE_ENGINE_MODE (ok or refuse) and optionally FAKE_ENGINE_LISTEN (127.0.0.1 or 0.0.0.0)')
  process.exit(2)
}
appendFileSync(file, '')

const kept = ['host', 'origin', 'sec-fetch-site', 'content-type', 'forwarded', 'x-forwarded-for', 'x-forwarded-host', 'x-forwarded-proto', 'via', 'x-probe']
const tokens = new Set()
const identityNotice = { id: 'identity', text: 'Set the name and email agents commit with. No session starts until they are set: an agent with none may commit with the email of its sign-in, which a push makes public. For GitHub, use your noreply address.', action: 'Set Git name and email' }
const freshEngine = {
  'POST /api/projects': () => ({ projects: [], cloning: [], hosts: [], repos: true, starters: [], reviewer: null, readiness: [identityNotice], offerHosts: ['https://github.com', 'https://gitlab.com'], hostNotes: { 'https://gitlab.com': 'Pull requests and issues work only on GitHub.' } }),
  'POST /api/backup': () => ({ drops: [], copies: [], last: null, needClone: [], canImport: true, why: '' }),
  'POST /api/claude-login': () => ({ reviewer: false, agentsExpect: 'any', reviewersExpect: 'any', each: [] }),
  'POST /api/commit-identity': () => ({ identity: null }),
  'POST /api/limits': () => ({ type: 'limits', usage: { plan: '', windows: [] }, meter: [], sessions: [], projects: [], expiry: [], paused: [], unread: false }),
}

function record(req, body, status, meta) {
  const headers = {}
  for (const name of kept) if (req.headers[name] !== undefined) headers[name] = req.headers[name]
  const auth = req.headers.authorization ?? ''
  const line = { at: new Date().toISOString(), to: `${req.method} ${req.url}`, headers, body, meta: { status, bearer: auth.startsWith('Bearer ') ? (tokens.has(auth.slice(7)) ? 'issued' : 'unknown') : 'none', ...meta } }
  appendFileSync(file, JSON.stringify(line) + '\n')
}

function json(res, status, value) {
  res.writeHead(status, { 'Content-Type': 'application/json; charset=utf-8', 'Cache-Control': 'no-store' })
  res.end(JSON.stringify(value))
}

createServer((req, res) => {
  const chunks = []
  req.on('data', c => chunks.push(c))
  req.on('end', () => {
    const raw = Buffer.concat(chunks).toString('utf8')
    let body = null
    if (raw) {
      try { body = JSON.parse(raw) } catch { body = raw }
    }
    const auth = req.headers.authorization ?? ''
    const issued = auth.startsWith('Bearer ') && tokens.has(auth.slice(7))
    const route = `${req.method} ${req.url}`
    if (route === 'POST /api/session') {
      if (mode === 'refuse') {
        record(req, body, 403, {})
        return json(res, 403, { error: 'origin', message: 'The engine takes requests only from its own page. Open the page at its own address.' })
      }
      const token = randomBytes(32).toString('base64url')
      tokens.add(token)
      record(req, body, 200, {})
      return json(res, 200, { token })
    }
    if (!issued && req.url.startsWith('/api/')) {
      record(req, body, 401, {})
      return json(res, 401, { error: 'token', message: "The page's key is missing or isn't one the engine issued. Reload the page to sign in." })
    }
    if (route === 'GET /api/events') {
      record(req, body, 200, {})
      res.writeHead(200, { 'Content-Type': 'application/x-ndjson; charset=utf-8', 'Cache-Control': 'no-store' })
      res.write(JSON.stringify({ type: 'hello', stream: randomBytes(12).toString('hex'), sessions: [], supervisor: '', compose: 'docker compose -p software-factory', imageTypes: ['image/gif', 'image/jpeg', 'image/png', 'image/webp'] }) + '\n')
      res.write(JSON.stringify({ away: [], awayAll: false, type: 'halt' }) + '\n')
      return
    }
    if (route === 'POST /api/update') {
      record(req, body, 200, {})
      return json(res, 200, { running: '0.3.0', forced: false, unreadable: false, development: false, result: 'current', checked: Date.now(), update: null })
    }
    if (Object.hasOwn(freshEngine, route)) {
      record(req, body, 200, {})
      return json(res, 200, freshEngine[route]())
    }
    if (route === 'POST /api/probe') {
      record(req, body, 200, {})
      return json(res, 200, { probed: true })
    }
    record(req, body, 404, {})
    return json(res, 404, { error: 'route', message: 'The engine has no such route.' })
  })
}).listen(port, listen, () => console.log(`fake-engine: ${mode} engine listening on ${listen}:${port}`))
