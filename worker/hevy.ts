import { seal, unseal } from './crypto.ts'
import { disconnectUser, getUser, type User } from './db.ts'
import { dayNumber, weekStart } from '../src/lib/streaks.ts'

// Talks to Hevy: https://developers.hevy.com

export type Env = {
  DB: D1Database
  ASSETS: Fetcher
  HEVY_CLIENT_ID?: string
  HEVY_CLIENT_SECRET?: string
  /** Only changed by the tests, to point at a stand-in for Hevy. */
  HEVY_WEB: string
  HEVY_API: string
}

export type Tokens = { access_token: string; refresh_token: string; expires_in: number }
type HevyWorkout = { id: string; start_time: string; created_at?: string; media?: { type: 'image' | 'video'; url: string }[] }

const DAY = 86_400_000
const wait = (ms: number) => new Promise(r => setTimeout(r, ms))

export class HevyError extends Error {
  status: number
  code?: string
  constructor(what: string, status: number, code?: string) {
    super(`Hevy ${what} failed: ${status}${code ? ` ${code}` : ''}`)
    this.status = status
    this.code = code
  }
}

export async function requestTokens<T extends Tokens>(env: Env, fields: Record<string, string>): Promise<T> {
  const response = await fetch(`${env.HEVY_WEB}/api/token`, {
    method: 'POST',
    body: new URLSearchParams({ ...fields, client_id: env.HEVY_CLIENT_ID!, client_secret: env.HEVY_CLIENT_SECRET! }),
  })
  if (!response.ok) {
    const { error } = await response.json<{ error?: unknown }>().catch(() => ({ error: undefined }))
    throw new HevyError('sign-in', response.status, typeof error === 'string' ? error.slice(0, 60) : undefined)
  }
  return response.json<T>()
}

export async function saveTokens(env: Env, id: string, t: Tokens) {
  const [access, refresh] = await Promise.all([seal(t.access_token, env.HEVY_CLIENT_SECRET!), seal(t.refresh_token, env.HEVY_CLIENT_SECRET!)])
  await env.DB.prepare('UPDATE users SET access_token = ?, access_expires = ?, refresh_token = ?, refresh_lock = 0 WHERE id = ?')
    .bind(access, Date.now() + t.expires_in * 1000, refresh, id).run()
}

/** A refresh token works once, so only one request at a time may use it. The others wait for its result. */
async function accessToken(env: Env, id: string): Promise<string | undefined> {
  for (let attempt = 0; attempt < 12; attempt++) {
    const user = await getUser(env.DB, id)
    if (!user?.access_token || !user.refresh_token) return
    const now = Date.now()
    if (user.access_expires > now + 120_000) return unseal(user.access_token, env.HEVY_CLIENT_SECRET!)

    const lock = await env.DB.prepare('UPDATE users SET refresh_lock = ? WHERE id = ? AND refresh_lock < ? AND refresh_token = ?')
      .bind(now + 20_000, id, now, user.refresh_token).run()
    if (!lock.meta.changes) { await wait(500); continue }
    try {
      const fresh = await requestTokens(env, { grant_type: 'refresh_token', refresh_token: await unseal(user.refresh_token, env.HEVY_CLIENT_SECRET!) })
      await saveTokens(env, id, fresh)
      return fresh.access_token
    } catch (e) {
      // Only this answer means the person disconnected. Anything else may be our own setup or an outage.
      if (e instanceof HevyError && e.code === 'invalid_grant') { await disconnectUser(env.DB, id); return }
      await env.DB.prepare('UPDATE users SET refresh_lock = 0 WHERE id = ?').bind(id).run()
      throw e
    }
  }
  throw new Error('Timed out waiting for a token refresh')
}

async function get<T>(env: Env, token: string, path: string): Promise<T> {
  const response = await fetch(env.HEVY_API + path, { headers: { authorization: `Bearer ${token}` } })
  if (!response.ok) throw new HevyError(path.split('?')[0].replace(/[0-9a-f-]{36}/, '{id}'), response.status)
  return response.json<T>()
}

function save(env: Env, user: User, w: HevyWorkout) {
  const at = Date.parse(w.created_at ?? w.start_time)
  const url = w.media?.find(m => m.type === 'image' && m.url.startsWith('https://'))?.url
  const photo = user.share_photos && url && at > Date.now() - DAY ? url : null
  return env.DB.prepare('INSERT OR REPLACE INTO workouts (id, user_id, day, photo_url, photo_at) VALUES (?, ?, ?, ?, ?)')
    .bind(w.id, user.id, dayNumber(w.start_time, user.time_zone), photo, photo && at)
}

/** Brings one person's workouts up to date: everything we need the first time, then only what changed. */
export async function sync(env: Env, id: string) {
  const started = Date.now()
  await env.DB.prepare('UPDATE users SET checked_at = ? WHERE id = ?').bind(started, id).run()
  const token = await accessToken(env, id)
  const user = token && await getUser(env.DB, id)
  if (!user) return
  const writes: D1PreparedStatement[] = []

  if (user.synced_at === null) {
    // Back to the start of their oldest streak, and at least far enough to fill the month view.
    const oldest = await env.DB.prepare('SELECT MIN(since) AS since FROM partners WHERE a = ?1 OR b = ?1').bind(id).first<{ since: number | null }>()
    const from = Math.min(weekStart(Math.floor((oldest?.since ?? started) / DAY)) - 1, started / DAY - 35)
    for (let page = 1; page <= 40; page++) {
      const { workouts, page_count } = await get<{ workouts: HevyWorkout[]; page_count: number }>(env, token, `/v1/workouts?page=${page}&pageSize=10`)
      writes.push(...workouts.map(w => save(env, user, w)))
      if (page >= page_count || !workouts.length || workouts.every(w => Date.parse(w.start_time) / DAY < from)) break
    }
  } else {
    const since = encodeURIComponent(new Date(user.synced_at - 60_000).toISOString())
    type Event = { type: 'updated'; workout: HevyWorkout } | { type: 'deleted'; id: string }
    const events: Event[] = []
    for (let page = 1; page <= 20; page++) {
      const { events: found, page_count } = await get<{ events: Event[]; page_count: number }>(env, token, `/v1/workouts/events?page=${page}&pageSize=10&since=${since}`)
      events.push(...found)
      if (page >= page_count || !found.length) break
    }
    // Newest first, so apply them in reverse.
    for (const e of events.reverse())
      writes.push(e.type === 'deleted' ? env.DB.prepare('DELETE FROM workouts WHERE user_id = ? AND id = ?').bind(id, e.id) : save(env, user, e.workout))
  }
  writes.push(env.DB.prepare('UPDATE users SET synced_at = ? WHERE id = ?').bind(started, id))
  await env.DB.batch(writes)
}

/** Someone just saved a workout. */
export async function addWorkout(env: Env, userId: string, workoutId: string) {
  const token = await accessToken(env, userId)
  const user = token && await getUser(env.DB, userId)
  if (user) await save(env, user, await get<HevyWorkout>(env, token, `/v1/workouts/${encodeURIComponent(workoutId)}`)).run()
}
