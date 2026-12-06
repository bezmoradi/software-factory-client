import { spawn } from 'node:child_process'
import { watch } from 'node:fs'
import { join } from 'node:path'
import { clientPort, engineURL, root, say, stateDir, stop } from './config.ts'
import { serve, type Serving } from './main.ts'

const folders: Record<string, RegExp> = {
  '': /^([a-z][a-z0-9-]*\.ts|index\.html|icon\.svg|docs\.md)$/,
  components: /^[a-z][a-z0-9-]*\.ts$/,
  lib: /^[a-z][a-z0-9-]*\.ts$/,
  styles: /^[a-z][a-z0-9-]*\.css$/,
}

function build(): Promise<boolean> {
  return new Promise(resolve => {
    const child = spawn('npm', ['run', '-s', 'build'], { cwd: root, stdio: 'inherit' })
    child.on('error', () => resolve(false))
    child.on('exit', code => resolve(code === 0))
  })
}

if (!await build()) stop("the page didn't build. Fix the error, then run npm run dev again.")

const port = clientPort()
const origin = `http://127.0.0.1:${port}`
const engine = engineURL()
let serving: Serving
try {
  serving = await serve({ port, engine, dist: join(root, 'dist'), stateDir: stateDir() })
} catch (err) {
  stop(`the page's server didn't start on ${origin}: ${err instanceof Error ? err.message : String(err)}. Set SF_CLIENT_PORT to another port.`)
}

let running = false
let again = false
let timer: ReturnType<typeof setTimeout> | undefined

async function rebuild(): Promise<void> {
  if (running) {
    again = true
    return
  }
  running = true
  say('Change seen, rebuilding…')
  if (!await build()) {
    say("The page didn't build, so the server keeps serving the last build. Fix the error and save again.")
  } else {
    try {
      await serving.reload()
      say('Rebuilt. Reload the browser to see the change.')
    } catch (err) {
      say(`The build couldn't be loaded (${err instanceof Error ? err.message : String(err)}), so the server keeps serving the last build. Save again.`)
    }
  }
  running = false
  if (again) {
    again = false
    void rebuild()
  }
}

for (const [folder, names] of Object.entries(folders)) {
  watch(join(root, folder), (_event, name) => {
    if (!name || !names.test(name.toString())) return
    clearTimeout(timer)
    timer = setTimeout(() => void rebuild(), 200)
  })
}

say(`Watching the page's files; the page is at ${origin}. It talks to the engine at ${engine.origin}, which this doesn't start: run make dev in the engine's checkout (with SF_CLIENT_ORIGIN=${origin} unless that is http://127.0.0.1:7790, which the engine trusts by default). Ctrl-C stops watching.`)
