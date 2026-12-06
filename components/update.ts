import { answerOf, type EngineAnswer } from '../api.ts'
import { actionButton, button, el, statusLine, visible } from '../lib/dom.ts'
import { modal } from '../lib/dialog.ts'
import { icon } from './icon.ts'
import { codeBlock } from './code-block.ts'

type Post = (path: string, body: unknown) => Promise<EngineAnswer>

interface Release {
  version: string
}

export interface UpdateView {
  running: string
  forced: boolean
  unreadable: boolean
  development: boolean
  result: string
  update: Release | null
}

const ROUTE = '/api/update'
const REPO = 'https://github.com/bezmoradi/software-factory'
const VERSION = /^(0|[1-9][0-9]{0,8})\.(0|[1-9][0-9]{0,8})\.(0|[1-9][0-9]{0,8})$/
const CLIENT = 'https://github.com/bezmoradi/software-factory-client'
const KIND = /^[a-z][a-z-]{0,40}$/
const RELOAD_MS = 60 * 60 * 1000
const SOON_MS = 15_000
const SOON_TRIES = 8

let post: Post = () => answerOf(null)
let view: UpdateView | null = null
let timer = 0
let soon = 0
let tries = 0
const painted = new Set<{ paint(): void }>()

function releaseOf(v: unknown): Release | null {
  if (v === null || typeof v !== 'object') return null
  const r = v as Record<string, unknown>
  if (typeof r.version !== 'string' || !VERSION.test(r.version)) return null
  return { version: r.version }
}

export function updateOf(v: unknown): UpdateView | null {
  if (v === null || typeof v !== 'object') return null
  const r = v as Record<string, unknown>
  if (typeof r.running !== 'string') return null
  return {
    running: VERSION.test(r.running) ? r.running : '',
    forced: r.forced === true,
    unreadable: r.unreadable === true,
    development: r.development === true,
    result: typeof r.result === 'string' && KIND.test(r.result) ? r.result : '',
    update: releaseOf(r.update),
  }
}

function settle() {
  clearTimeout(soon)
  if (view && !view.forced && !view.unreadable && view.result === 'not-yet' && tries < SOON_TRIES) {
    tries++
    soon = window.setTimeout(() => void loadUpdate(), SOON_MS)
    return
  }
  tries = 0
}

function paintAll() {
  for (const node of painted) node.paint()
}

async function call(body: Record<string, unknown>): Promise<{ ok: boolean; message: string }> {
  const a = await post(ROUTE, body)
  const next = a.ok ? updateOf(a.body) : null
  if (next) {
    view = next
    paintAll()
    settle()
    return { ok: true, message: '' }
  }
  return { ok: false, message: a.message }
}

export function initUpdates(p: Post): void {
  post = p
  clearInterval(timer)
  timer = window.setInterval(() => void loadUpdate(), RELOAD_MS)
}

export async function loadUpdate(): Promise<void> {
  await call({})
}

function link(href: string, text: string): HTMLAnchorElement {
  const a = el('a', '', text)
  a.href = href
  a.target = '_blank'
  a.rel = 'noopener noreferrer'
  return a
}

function para(cls: string, ...parts: (string | Node)[]): HTMLParagraphElement {
  const p = el('p', cls)
  p.append(...parts)
  return p
}

function code(text: string): HTMLElement {
  return el('code', '', text)
}

function command(text: string, what: string, wrap = true): HTMLElement {
  return codeBlock({ text: visible(text), label: `The ${what}`, copy: { text, label: `Copy the ${what}` }, look: 'terminal', wrap })
}

function clientSteps(): HTMLElement {
  const box = el('section', 'update-steps')
  const steps = el('ol', 'small update-list')
  const pull = el('li')
  pull.append(para('', 'Get the new client, which names the engine release it works with:'), command('git pull', 'pull command'))
  const install = el('li')
  install.append(para('', 'Install its packages:'), command('npm ci', 'install command'))
  const start = el('li')
  start.append(para('', 'Start it again; it installs the engine release it names and keeps the volumes:'), command('npm start', 'start command'))
  steps.append(pull, install, start)
  box.append(
    el('h3', 'update-subhead', 'If you started it with npm start'),
    para('small', 'In your clone of ', link(CLIENT, 'software-factory-client'), '. A new engine release reaches you once the client names it, so the page and the engine stay a pair that was checked together. Set SF_CLIENT_PORT, SF_PORT or SF_DOCKER_GID the same way again if you set them.'),
    steps,
  )
  return box
}

function sourceSteps(development: boolean): HTMLElement {
  const box = el('section', 'update-steps')
  const steps = el('ol', 'small update-list')
  const pull = el('li')
  pull.append(para('', 'Get the new engine code, in your clone of the engine:'), command('git pull', 'pull command'))
  const up = el('li')
  up.append(para('', 'Rebuild and restart it, from your clone of software-factory-client:'), command('SF_ENGINE_DIR="$(cd ../software-factory && pwd)" npm start', 'rebuild command'))
  steps.append(pull, up)
  box.append(
    el('h3', 'update-subhead', development ? 'This engine runs a development image, built from source' : 'If you run the engine from source'),
    para('small', 'Stop ', code('make dev'), ' first if it runs, and read what the pull brings before you build it. Pull software-factory-client too, so the page matches the engine.'),
    steps,
  )
  return box
}

function keepsAndStops(): HTMLElement {
  const box = el('section', 'update-steps')
  const list = el('ul', 'small update-list')
  for (const text of [
    'Running sessions stop when the containers are recreated. Each one comes back Stopped and wakes in the new version when you press Wake, with its conversation.',
    'Projects, git host tokens, logins, reviews, settings and the audit stay in their volumes, since the project name stays software-factory.',
    'The engine installs the agent versions the new release pins when it starts. The open page signs in again once the new engine is up.',
  ]) list.append(el('li', '', text))
  box.append(el('h3', 'update-subhead', 'What an update keeps and stops'), list)
  return box
}

export function openUpdate(): void {
  const r = view?.update
  if (!view || !r) return
  const running = view.running
  const development = view.development
  const title = `Update to Software Factory ${r.version}`
  const said = statusLine('small warn')
  const later = actionButton('Remind me later', 'ghost small', async () => {
    const a = await call({ later: r.version })
    if (a.ok) return m.close()
    said.textContent = a.message
  })
  later.title = `Hides this until a release newer than ${r.version} is out`
  const tag = `v${r.version}`
  const steps = development ? [sourceSteps(true), clientSteps()] : [clientSteps(), sourceSteps(false)]
  const m = modal({
    kind: 'update',
    title,
    docs: 'update-to-software-factory',
    body: [
      para('small', running ? `You run ${running}. ` : '', `Release ${r.version} is out: `, link(`${REPO}/releases/tag/${tag}`, `${tag} on GitHub`), '.'),
      para('small muted', 'Software Factory never updates itself. Nothing changes until you run the steps below yourself.'),
      ...steps,
      keepsAndStops(),
      said,
    ],
    lead: [later],
    actions: [button('Close', 'primary small', () => m.close())],
    focus: 'heading',
  })
}

class SfUpdate extends HTMLElement {
  connectedCallback() {
    painted.add(this)
    this.paint()
  }

  disconnectedCallback() {
    painted.delete(this)
  }

  paint() {
    const r = view?.update
    if (!r) {
      this.hidden = true
      this.replaceChildren()
      return
    }
    const text = `Update to ${r.version}`
    const existing = this.querySelector('button')
    if (existing?.textContent === text) {
      this.hidden = false
      return
    }
    const b = button('', 'primary small update-open', () => openUpdate())
    const badge = el('span', 'update-badge')
    badge.setAttribute('aria-hidden', 'true')
    b.append(icon('download', 'icon update-icon'), el('span', 'update-open-text', text), badge)
    b.setAttribute('aria-haspopup', 'dialog')
    b.title = `Software Factory ${r.version} is out. Shows how to update; nothing updates by itself.`
    this.replaceChildren(b)
    this.hidden = false
  }
}

customElements.define('sf-update', SfUpdate)

declare global {
  interface HTMLElementTagNameMap {
    'sf-update': SfUpdate
  }
}
