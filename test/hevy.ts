import { createHmac, randomUUID } from 'node:crypto'
import { createServer } from 'node:http'
import type { AddressInfo } from 'node:net'

// A stand-in for Hevy that follows https://developers.hevy.com, strictly: codes and refresh tokens work once.

export const CLIENT = { id: 'test-client', secret: 'test-secret' }
export type Workout = { id: string; title: string; start_time: string; end_time: string; created_at: string; updated_at: string; media: { type: string; url: string }[]; exercises: unknown[] }

export async function startHevy() {
  const people = new Map<string, { id: string; username: string; workouts: Workout[]; deleted: { id: string; deleted_at: string }[] }>()
  const codes = new Map<string, string>(), access = new Map<string, string>(), refresh = new Map<string, string>()
  const hevy = {
    url: '', loggingInAs: '', decline: false, expiresIn: 3600, down: false, refreshes: 0,
    addPerson(username: string) {
      const id = randomUUID()
      people.set(id, { id, username, workouts: [], deleted: [] })
      return id
    },
    addWorkout(userId: string, start: Date, photo?: string) {
      const at = start.toISOString()
      const now = new Date().toISOString()
      const workout: Workout = { id: randomUUID(), title: 'Secret plan', start_time: at, end_time: at, created_at: at, updated_at: now, exercises: [{ title: 'Bench Press' }],
        media: photo ? [{ type: 'image', url: photo }] : [] }
      people.get(userId)!.workouts.push(workout)
      return workout.id
    },
    removeWorkout(userId: string, id: string) {
      const p = people.get(userId)!
      p.workouts = p.workouts.filter(w => w.id !== id)
      p.deleted.push({ id, deleted_at: new Date().toISOString() })
    },
    /** What happens when someone disconnects the app in Hevy's settings. */
    revoke(userId: string) {
      for (const tokens of [access, refresh]) for (const [t, u] of tokens) if (u === userId) tokens.delete(t)
    },
    webhook(to: string, userId: string, workoutId: string, secret = CLIENT.secret) {
      const body = JSON.stringify({ type: 'workout.created', workoutId, userId })
      return fetch(`${to}/hevy-webhook`, { method: 'POST', body, headers: { 'content-type': 'application/json', 'hevy-signature': `sha256=${createHmac('sha256', secret).update(body).digest('hex')}` } })
    },
    close: () => server.close(),
  }
  const server = createServer(async (req, res) => {
    const url = new URL(req.url!, 'http://hevy')
    const send = (status: number, data?: unknown) => { res.writeHead(status, { 'content-type': 'application/json' }); res.end(data ? JSON.stringify(data) : '') }
    let body = ''
    for await (const chunk of req) body += chunk
    if (hevy.down) return send(503)

    if (url.pathname === '/oauth/authorize') {
      const back = new URL(url.searchParams.get('redirect_uri')!)
      back.searchParams.set('state', url.searchParams.get('state')!)
      if (hevy.decline) back.searchParams.set('error', 'access_denied')
      else { const code = randomUUID(); codes.set(code, hevy.loggingInAs); back.searchParams.set('code', code) }
      res.writeHead(302, { location: back.href })
      return res.end()
    }
    if (url.pathname === '/api/token') {
      const form = new URLSearchParams(body)
      if (form.get('client_id') !== CLIENT.id || form.get('client_secret') !== CLIENT.secret) return send(401, { error: 'invalid_client' })
      const isRefresh = form.get('grant_type') === 'refresh_token'
      const [from, key] = isRefresh ? [refresh, form.get('refresh_token')!] : [codes, form.get('code')!]
      const userId = from.get(key)
      if (!userId) return send(400, { error: 'invalid_grant' })
      from.delete(key)
      if (isRefresh) hevy.refreshes++
      const tokens = { access_token: randomUUID(), refresh_token: randomUUID(), token_type: 'Bearer', expires_in: hevy.expiresIn }
      access.set(tokens.access_token, userId)
      refresh.set(tokens.refresh_token, userId)
      return send(200, isRefresh ? tokens : { ...tokens, user_id: userId, username: people.get(userId)!.username, profile_pic: null })
    }

    const person = people.get(access.get(req.headers.authorization?.replace('Bearer ', '') ?? '') ?? '')
    if (!person) return send(401)
    const page = Number(url.searchParams.get('page') ?? 1), size = Number(url.searchParams.get('pageSize') ?? 10)
    if (size > 10) return send(400)
    const paged = <T>(all: T[]) => ({ page, page_count: Math.max(1, Math.ceil(all.length / size)), items: all.slice((page - 1) * size, page * size) })
    if (url.pathname === '/v1/workouts') {
      const { items, ...rest } = paged([...person.workouts].sort((a, b) => b.start_time.localeCompare(a.start_time)))
      return send(200, { ...rest, workouts: items })
    }
    if (url.pathname === '/v1/workouts/events') {
      const since = new Date(url.searchParams.get('since')!).toISOString()
      const all = [...person.workouts.map(w => ({ at: w.updated_at, type: 'updated', workout: w })), ...person.deleted.map(d => ({ at: d.deleted_at, type: 'deleted', ...d }))]
      const { items, ...rest } = paged(all.filter(e => e.at >= since).sort((a, b) => b.at.localeCompare(a.at)))
      return send(200, { ...rest, events: items })
    }
    const one = person.workouts.find(w => url.pathname === `/v1/workouts/${w.id}`)
    return one ? send(200, one) : send(404)
  })
  await new Promise<void>(r => server.listen(0, '127.0.0.1', r))
  hevy.url = `http://127.0.0.1:${(server.address() as AddressInfo).port}`
  return hevy
}
