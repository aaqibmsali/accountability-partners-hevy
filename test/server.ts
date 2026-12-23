import { spawn } from 'node:child_process'
import { mkdtemp, rm } from 'node:fs/promises'
import { createServer, type AddressInfo } from 'node:net'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { CLIENT } from './hevy.ts'

const freePort = () => new Promise<number>(done => {
  const s = createServer().listen(0, '127.0.0.1', () => { const { port } = s.address() as AddressInfo; s.close(() => done(port)) })
})

/** Runs the real app locally with an empty database, pointed at the given Hevy. */
export async function startApp(hevyUrl: string) {
  const [port, inspector, data] = await Promise.all([freePort(), freePort(), mkdtemp(join(tmpdir(), 'partners-'))])
  const vars = { HEVY_WEB: hevyUrl, HEVY_API: hevyUrl, HEVY_CLIENT_ID: CLIENT.id, HEVY_CLIENT_SECRET: CLIENT.secret }
  const app = spawn('node_modules/.bin/wrangler', ['dev', '--ip', '127.0.0.1', '--port', `${port}`, '--inspector-port', `${inspector}`, '--persist-to', data, '--test-scheduled',
    ...Object.entries(vars).flatMap(([k, v]) => ['--var', `${k}:${v}`])], { env: { ...process.env, WRANGLER_SEND_METRICS: 'false', CI: '1' }, detached: true })
  let log = ''
  app.stdout.on('data', d => { log += d })
  app.stderr.on('data', d => { log += d })
  const url = `http://127.0.0.1:${port}`
  for (let i = 0; ; i++) {
    if (await fetch(`${url}/api/state`).then(r => r.ok, () => false)) break
    if (i > 100) throw new Error(`The app didn't start:\n${log}`)
    await new Promise(r => setTimeout(r, 200))
  }
  return { url, log: () => log, async close() { process.kill(-app.pid!); await rm(data, { recursive: true, force: true }) } }
}

/** One person's browser: keeps cookies and follows redirects. */
export function browser(url: string) {
  const cookies = new Map<string, string>()
  const request = async (to: string, init: RequestInit = {}): Promise<Response> => {
    const target = new URL(to, url)
    const headers = new Headers(init.headers)
    if (target.origin === url) headers.set('cookie', [...cookies].map(c => c.join('=')).join('; '))
    const response = await fetch(target, { ...init, headers, redirect: 'manual' })
    for (const c of response.headers.getSetCookie()) {
      const [, name, value] = /^([^=]+)=([^;]*)/.exec(c)!
      if (/Max-Age=0\b/.test(c)) cookies.delete(name); else cookies.set(name, value)
    }
    return response
  }
  return {
    cookies, request,
    async visit(to: string) {
      let response = await request(to), at = to
      while (response.status === 302) { at = response.headers.get('location')!; response = await request(at) }
      return { at, response }
    },
    state: async () => (await request('/api/state')).json() as Promise<any>,
    async post(path: string, body: object = {}, origin = url) {
      const response = await request(path, { method: 'POST', body: JSON.stringify(body), headers: { 'content-type': 'application/json', origin } })
      return { status: response.status, ...await response.json() as any }
    },
  }
}
