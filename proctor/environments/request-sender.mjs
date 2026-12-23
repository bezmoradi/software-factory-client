import { createServer, request } from 'node:http'
import { once } from 'node:events'

const port = Number(process.env.REQUEST_SENDER_PORT)
const [pageHost, pagePort] = (process.env.REQUEST_SENDER_PAGE ?? '').split(':')
const listen = process.env.REQUEST_SENDER_LISTEN || '127.0.0.1'
if (!Number.isInteger(port) || !pageHost || !Number.isInteger(Number(pagePort)) || !['127.0.0.1', '0.0.0.0'].includes(listen)) {
  console.error('request-sender: set REQUEST_SENDER_PORT, REQUEST_SENDER_PAGE (host:port) and optionally REQUEST_SENDER_LISTEN (127.0.0.1 or 0.0.0.0)')
  process.exit(2)
}

async function readText(stream) {
  const chunks = []
  for await (const chunk of stream) chunks.push(chunk)
  return Buffer.concat(chunks).toString('utf8')
}

function parsed(text) {
  try { return JSON.parse(text) } catch { return text }
}

function start({ method, path, headers, text }) {
  const sent = request({ host: pageHost, port: Number(pagePort), method, path, headers: headers.flat(), agent: false })
  const answer = once(sent, 'response').then(async ([res]) => ({ status: res.statusCode, body: parsed(await readText(res)) }))
  const begun = new Promise((resolve, reject) => {
    sent.once('error', reject)
    if (text) sent.write(text.slice(0, -1), resolve)
    else resolve()
  })
  return { begun, answer, finish: () => sent.end(text?.slice(-1)) }
}

async function sendTogether(requests) {
  const started = requests.map(start)
  const answers = Promise.all(started.map(s => s.answer))
  await Promise.race([Promise.all(started.map(s => s.begun)), answers])
  for (const s of started) s.finish()
  return answers
}

createServer(async (req, res) => {
  const reply = (status, value) => {
    res.writeHead(status, { 'Content-Type': 'application/json; charset=utf-8' })
    res.end(JSON.stringify(value))
  }
  if (req.method === 'GET' && req.url === '/') return reply(200, { ready: true })
  if (req.method !== 'POST' || req.url !== '/send') return reply(404, { error: 'route' })
  try {
    reply(200, { answers: await sendTogether(JSON.parse(await readText(req)).requests) })
  } catch (error) {
    reply(502, { error: String(error) })
  }
}).listen(port, listen, () => console.log(`request-sender: listening on ${listen}:${port} for the page at ${pageHost}:${pagePort}`))
