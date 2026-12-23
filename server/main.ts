import { createServer, request, type IncomingHttpHeaders, type IncomingMessage, type OutgoingHttpHeaders, type Server, type ServerResponse } from 'node:http'
import { mkdir, readFile, readdir, rename, writeFile } from 'node:fs/promises'
import { randomBytes } from 'node:crypto'
import { join } from 'node:path'

export type Options = {
  port: number
  engine: URL
  dial?: { hostname: string, port: number }
  listen?: string
  dist: string
  stateDir: string
}

type Asset = { body: Buffer, kind: string }

type Saved = 'ok' | 'bad' | 'failed'

type Prefs = { theme?: string, scale?: number, bar?: string, keys?: string }

const pageCSP = "default-src 'none'; script-src 'self'; style-src 'self'; img-src 'self' blob:; font-src 'self'; connect-src 'self'; base-uri 'none'; form-action 'none'; frame-ancestors 'none'; object-src 'none'"
const indexMarks = 'data-theme="solarized-dark" data-scale="100" data-bar="left" data-keys="on"'
const assetName = /^[a-z][a-z0-9-]*\.(js|css|svg)$/
const themeRule = /^\[data-theme="([a-z0-9-]+)"\] \{/gm
const scaleRule = /^:root\[data-scale="(\d+)"\]/gm
const assetTypes: Record<string, string> = { js: 'text/javascript; charset=utf-8', css: 'text/css; charset=utf-8', svg: 'image/svg+xml' }
const folders = ['', 'components/', 'lib/', 'styles/']
const maxBody = 4096
const hopByHop = new Set(['connection', 'keep-alive', 'proxy-connection', 'proxy-authenticate', 'proxy-authorization', 'te', 'trailer', 'transfer-encoding', 'upgrade'])
const prefsFile = 'prefs.json'

const said = {
  host: (origin: string) => `The page answers only at ${origin}. Open it there.`,
  hosts: 'The request must name its host once. Send one Host header.',
  origin: "The page's server takes requests only from its own page. Open the page at its own address.",
  site: "The page's server takes requests only from its own page, not from another site.",
  route: "The page's server has no such route.",
  method: "The page's server doesn't take that method on this route.",
  type: "The page's server takes this request as JSON only, sent with Content-Type application/json.",
  query: "The page's server takes no query string on this route.",
  body: 'The request body must be one JSON object of at most 4 KiB.',
  fields: 'The request has a field this route doesn\'t take. Reload the page.',
  prefs: 'Only a theme, text size, bar side and key setting the page offers are saved. Reload the page and pick again.',
  saveFailed: "The page's settings couldn't be saved. Check that the client's state folder is writable.",
  missing: 'The page has no such file. Reload the page.',
  engine: (engine: string) => `Software Factory's engine doesn't answer at ${engine}. Start it, then reload the page.`,
  untrusted: (origin: string) => `The engine doesn't accept this page's address, ${origin}. Start the engine with SF_CLIENT_ORIGIN=${origin} (npm start does), then reload the page.`,
}

export type Serving = { server: Server, origin: string, reload: () => Promise<void> }

export async function serve(o: Options): Promise<Serving> {
  const origin = `http://127.0.0.1:${o.port}`
  const host = `127.0.0.1:${o.port}`
  const prefix = `/s/${randomBytes(6).toString('hex')}/`
  let { files, index, docs, themes, scales } = await loadBuild(o.dist, prefix)
  let saved = clean(await readPrefs(o.stateDir), themes, scales)

  const reload = async (): Promise<void> => {
    ({ files, index, docs, themes, scales } = await loadBuild(o.dist, prefix))
    saved = clean(saved, themes, scales)
  }

  const page = (): string => {
    const marks = `data-theme="${saved.theme ?? 'solarized-dark'}" data-scale="${saved.scale ?? 100}" data-bar="${saved.bar ?? 'left'}" data-keys="${saved.keys ?? 'on'}"`
    return index.replace(indexMarks, marks)
  }

  const savePrefs = async (update: Record<string, unknown>): Promise<Saved> => {
    const keys = Object.keys(update)
    if (keys.length === 0) return 'bad'
    const next: Prefs = { ...saved }
    for (const k of keys) {
      const v = update[k]
      if (k === 'theme' && typeof v === 'string' && themes.includes(v)) next.theme = v
      else if (k === 'scale' && typeof v === 'number' && Number.isInteger(v) && scales.includes(v)) next.scale = v
      else if (k === 'bar' && (v === 'left' || v === 'right')) next.bar = v
      else if (k === 'keys' && (v === 'on' || v === 'off')) next.keys = v
      else return 'bad'
    }
    try {
      await writePrefs(o.stateDir, next)
    } catch {
      return 'failed'
    }
    saved = next
    return 'ok'
  }

  let lastSave: Promise<unknown> = Promise.resolve()
  const savePrefsInTurn = (update: Record<string, unknown>): Promise<Saved> => {
    const save = lastSave.then(() => savePrefs(update))
    lastSave = save.catch(() => undefined)
    return save
  }

  const local = async (req: IncomingMessage, res: ServerResponse, path: string): Promise<void> => {
    if (req.method !== 'POST') return refuse(res, 405, 'method', said.method)
    if (req.headers.origin !== origin) return refuse(res, 403, 'origin', said.origin)
    if (!jsonType(req.headers)) return refuse(res, 415, 'type', said.type)
    const body = await readObject(req)
    if (!body) return refuse(res, 400, 'body', said.body)
    if (path === '/api/docs') {
      if (Object.keys(body).length !== 0) return refuse(res, 400, 'fields', said.fields)
      return send(res, 200, { text: docs })
    }
    const result = await savePrefsInTurn(body)
    if (result === 'bad') return refuse(res, 400, 'prefs', said.prefs)
    if (result === 'failed') return refuse(res, 500, 'server', said.saveFailed)
    send(res, 200, { ok: true })
  }

  const server = createServer((req, res) => {
    setPageHeaders(res)
    const url = req.url ?? '/'
    const path = url.split('?')[0] ?? '/'
    if (req.headersDistinct.host?.length !== 1) return refuse(res, 400, 'host', said.hosts)
    if (req.headers.host !== host) return refuse(res, 421, 'host', said.host(origin))
    const site = req.headers['sec-fetch-site']
    if (site !== undefined && site !== 'same-origin' && site !== 'none') return refuse(res, 403, 'site', said.site)
    if (req.headers.origin !== undefined && req.headers.origin !== origin) return refuse(res, 403, 'origin', said.origin)
    if (path === '/api/prefs' || path === '/api/docs') {
      if (url !== path) return refuse(res, 400, 'query', said.query)
      local(req, res, path).catch(() => refuse(res, 500, 'server', said.saveFailed))
      return
    }
    if (path.startsWith('/api/')) return forward(req, res, o.engine, o.dial ?? { hostname: o.engine.hostname, port: Number(o.engine.port) || 80 }, origin)
    if (req.method !== 'GET') return refuse(res, 405, 'method', said.method)
    if (path === '/') {
      res.setHeader('Clear-Site-Data', '"storage"')
      res.writeHead(200, { 'Content-Type': 'text/html; charset=utf-8' })
      res.end(page())
      return
    }
    const asset = path.startsWith(prefix) ? files.get(path.slice(prefix.length)) : undefined
    if (!asset) return refuse(res, 404, 'missing', said.missing)
    res.writeHead(200, { 'Content-Type': asset.kind })
    res.end(asset.body)
  })
  server.requestTimeout = 15 * 60 * 1000
  await new Promise<void>((resolve, reject) => {
    server.once('error', reject)
    server.listen(o.port, o.listen ?? '127.0.0.1', () => {
      server.off('error', reject)
      resolve()
    })
  })
  return { server, origin, reload }
}

function forward(req: IncomingMessage, res: ServerResponse, engine: URL, dial: { hostname: string, port: number }, origin: string): void {
  const headers: OutgoingHttpHeaders = {}
  for (const [k, v] of Object.entries(req.headers)) {
    if (v !== undefined && !hopByHop.has(k)) headers[k] = v
  }
  const framing = req.headers['transfer-encoding']
  if (framing !== undefined) headers['transfer-encoding'] = framing
  headers.host = engine.host
  const up = request({ hostname: dial.hostname, port: dial.port, method: req.method, path: req.url, headers })
  up.on('response', answer => {
    if (answer.statusCode === 403 && (answer.headers['content-type'] ?? '').startsWith('application/json')) {
      void explainRefusal(answer, res, origin)
      return
    }
    const out: OutgoingHttpHeaders = {}
    for (const [k, v] of Object.entries(answer.headers)) {
      if (v !== undefined && !hopByHop.has(k)) out[k] = v
    }
    res.writeHead(answer.statusCode ?? 502, out)
    answer.pipe(res)
    answer.on('error', () => res.destroy())
  })
  up.on('error', () => {
    if (!res.headersSent) refuse(res, 502, 'engine', said.engine(engine.origin))
    else res.destroy()
  })
  res.on('close', () => {
    if (!res.writableFinished) up.destroy()
  })
  req.pipe(up)
}

async function explainRefusal(answer: IncomingMessage, res: ServerResponse, origin: string): Promise<void> {
  const chunks: Buffer[] = []
  try {
    for await (const chunk of answer as AsyncIterable<Buffer>) chunks.push(chunk)
  } catch {
    res.destroy()
    return
  }
  const raw = Buffer.concat(chunks)
  let body: unknown = null
  try {
    body = JSON.parse(raw.toString('utf8'))
  } catch {}
  if (typeof body === 'object' && body !== null && (body as Record<string, unknown>).error === 'origin') {
    return refuse(res, 403, 'origin', said.untrusted(origin))
  }
  res.writeHead(403, { 'Content-Type': answer.headers['content-type'] ?? 'application/json; charset=utf-8' })
  res.end(raw)
}

async function loadBuild(dist: string, prefix: string): Promise<{ files: Map<string, Asset>, index: string, docs: string, themes: string[], scales: number[] }> {
  const files = await loadAssets(dist)
  const index = prefixed(await readFile(join(dist, 'index.html'), 'utf8'), prefix)
  const docs = await readFile(join(dist, 'docs.md'), 'utf8')
  const themes = [...(files.get('styles/themes.css')?.body.toString('utf8') ?? '').matchAll(themeRule)].map(m => m[1] ?? '')
  const scales = [...(files.get('styles/app.css')?.body.toString('utf8') ?? '').matchAll(scaleRule)].map(m => Number(m[1]))
  return { files, index, docs, themes, scales }
}

async function loadAssets(dist: string): Promise<Map<string, Asset>> {
  const files = new Map<string, Asset>()
  for (const folder of folders) {
    const entries = await readdir(join(dist, folder), { withFileTypes: true }).catch(() => [])
    for (const e of entries) {
      if (!e.isFile() || !assetName.test(e.name)) continue
      const kind = assetTypes[e.name.slice(e.name.lastIndexOf('.') + 1)]
      if (kind) files.set(folder + e.name, { body: await readFile(join(dist, folder, e.name)), kind })
    }
  }
  return files
}

function prefixed(html: string, prefix: string): string {
  return html.replace(/( (?:href|src)=")([^"]*)/g, (whole, attr: string, value: string) => {
    if (value === '' || value.startsWith('/') || value.startsWith('.') || /^[a-z]+:/.test(value)) return whole
    return attr + prefix + value
  })
}

function clean(p: Prefs, themes: string[], scales: number[]): Prefs {
  const out: Prefs = {}
  if (p.theme !== undefined && themes.includes(p.theme)) out.theme = p.theme
  if (p.scale !== undefined && scales.includes(p.scale)) out.scale = p.scale
  if (p.bar === 'left' || p.bar === 'right') out.bar = p.bar
  if (p.keys === 'on' || p.keys === 'off') out.keys = p.keys
  return out
}

async function readPrefs(dir: string): Promise<Prefs> {
  try {
    const text = await readFile(join(dir, prefsFile), 'utf8')
    if (text.length > maxBody) return {}
    const p: unknown = JSON.parse(text)
    return typeof p === 'object' && p !== null && !Array.isArray(p) ? p as Prefs : {}
  } catch {
    return {}
  }
}

async function writePrefs(dir: string, p: Prefs): Promise<void> {
  await mkdir(dir, { recursive: true, mode: 0o700 })
  const tmp = join(dir, `${prefsFile}.${randomBytes(4).toString('hex')}`)
  await writeFile(tmp, JSON.stringify(p), { mode: 0o600, flag: 'wx' })
  await rename(tmp, join(dir, prefsFile))
}

function jsonType(h: IncomingHttpHeaders): boolean {
  const t = (h['content-type'] ?? '').split(';')[0]?.trim().toLowerCase()
  return t === 'application/json'
}

async function readObject(req: IncomingMessage): Promise<Record<string, unknown> | null> {
  const chunks: Buffer[] = []
  let size = 0
  for await (const chunk of req as AsyncIterable<Buffer>) {
    size += chunk.length
    if (size > maxBody) return null
    chunks.push(chunk)
  }
  try {
    const v: unknown = JSON.parse(Buffer.concat(chunks).toString('utf8'))
    return typeof v === 'object' && v !== null && !Array.isArray(v) ? v as Record<string, unknown> : null
  } catch {
    return null
  }
}

function setPageHeaders(res: ServerResponse): void {
  res.setHeader('Content-Security-Policy', pageCSP)
  res.setHeader('X-Content-Type-Options', 'nosniff')
  res.setHeader('Referrer-Policy', 'no-referrer')
  res.setHeader('Cache-Control', 'no-store')
  res.setHeader('Cross-Origin-Opener-Policy', 'same-origin')
  res.setHeader('Cross-Origin-Resource-Policy', 'same-origin')
  res.setHeader('X-Frame-Options', 'DENY')
}

function send(res: ServerResponse, status: number, body: unknown): void {
  res.writeHead(status, { 'Content-Type': 'application/json; charset=utf-8' })
  res.end(JSON.stringify(body))
}

function refuse(res: ServerResponse, status: number, error: string, message: string): void {
  send(res, status, { error, message })
}
