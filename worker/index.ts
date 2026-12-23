import { isFromHevy, random, sha256 } from './crypto.ts'
import { deleteUser, getUser, prepare, type User } from './db.ts'
import { addWorkout, requestTokens, saveTokens, sync, type Env, type Tokens } from './hevy.ts'
import { dayNumber, weekStart, type Friend, type Member } from '../src/lib/streaks.ts'

const MINUTE = 60_000
const DAY = 86_400_000
const SESSION_DAYS = 60
const INVITE_DAYS = 7
const MAX_PARTNERS = 30

const json = (data: unknown, status = 200) => Response.json(data, { status, headers: { 'cache-control': 'no-store' } })
const fail = (status: number, error: string) => json({ error }, status)

const cookie = (name: string, value: string, seconds: number) => `__Host-${name}=${value}; Path=/; HttpOnly; Secure; SameSite=Lax; Max-Age=${seconds}`
const readCookie = (request: Request, name: string) =>
  request.headers.get('cookie')?.split(/;\s*/).find(c => c.startsWith(`__Host-${name}=`))?.slice(name.length + 8)
function redirect(to: string, ...cookies: string[]) {
  const headers = new Headers({ location: to, 'cache-control': 'no-store' })
  for (const c of cookies) headers.append('set-cookie', c)
  return new Response(null, { status: 302, headers })
}

const isCode = (s: unknown): s is string => typeof s === 'string' && /^[0-9a-f]{48}$/.test(s)
function isTimeZone(s: unknown): s is string {
  try { return typeof s === 'string' && !!s && !!new Intl.DateTimeFormat('en', { timeZone: s }) } catch { return false }
}

async function sessionUser(request: Request, env: Env): Promise<User | null> {
  const token = readCookie(request, 'session')
  if (!token) return null
  return env.DB.prepare('SELECT users.* FROM sessions JOIN users ON users.id = sessions.user_id WHERE hash = ? AND expires > ?').bind(await sha256(token), Date.now()).first<User>()
}

// Sign in with Hevy

function login(url: URL, env: Env) {
  const state = random()
  const zone = url.searchParams.get('tz')
  const join = url.searchParams.get('join')
  const kept = new URLSearchParams({ state, tz: isTimeZone(zone) ? zone : 'UTC', join: isCode(join) ? join : '' })
  const to = new URL(`${env.HEVY_WEB}/oauth/authorize`)
  to.search = new URLSearchParams({ client_id: env.HEVY_CLIENT_ID!, redirect_uri: `${url.origin}/auth/callback`, state }).toString()
  return redirect(to.href, cookie('oauth', encodeURIComponent(kept.toString()), 600))
}

async function callback(request: Request, url: URL, env: Env) {
  const kept = new URLSearchParams(decodeURIComponent(readCookie(request, 'oauth') ?? ''))
  const home = isCode(kept.get('join')) ? `/join/${kept.get('join')}` : '/'
  const done = cookie('oauth', '', 0)
  const code = url.searchParams.get('code')
  if (!kept.get('state') || kept.get('state') !== url.searchParams.get('state')) return redirect(`${home}?login=expired`, done)
  if (!code) return redirect(`${home}?login=declined`, done)

  let person: Tokens & { user_id: string; username: string; profile_pic: string | null }
  try {
    person = await requestTokens(env, { grant_type: 'authorization_code', code })
  } catch (e) {
    console.error(e instanceof Error ? e.message : 'Sign-in failed')
    return redirect(`${home}?login=failed`, done)
  }
  const { user_id: id } = person
  const session = random()
  await env.DB.batch([
    env.DB.prepare(`INSERT INTO users (id, name, avatar, time_zone) VALUES (?, ?, ?, ?)
      ON CONFLICT (id) DO UPDATE SET name = excluded.name, avatar = excluded.avatar, time_zone = excluded.time_zone, disconnected_at = NULL`)
      .bind(id, person.username, person.profile_pic ?? null, kept.get('tz')),
    env.DB.prepare('INSERT INTO sessions (hash, user_id, expires) VALUES (?, ?, ?)').bind(await sha256(session), id, Date.now() + SESSION_DAYS * DAY),
  ])
  await saveTokens(env, id, person)
  // If this fails, the first page load tries again.
  await sync(env, id).catch(e => console.error(e instanceof Error ? e.message : 'Sync failed'))
  return redirect(home, done, cookie('session', session, SESSION_DAYS * 86_400))
}

// What the app shows

async function member(env: Env, user: User, id: string): Promise<Member> {
  const [goals, workouts, photo] = await env.DB.batch<any>([
    env.DB.prepare('SELECT week, goal FROM goals WHERE user_id = ? ORDER BY week').bind(user.id),
    env.DB.prepare('SELECT DISTINCT day FROM workouts WHERE user_id = ?').bind(user.id),
    env.DB.prepare('SELECT photo_url, photo_at FROM workouts WHERE user_id = ? AND photo_url IS NOT NULL AND photo_at > ? ORDER BY photo_at DESC LIMIT 1').bind(user.id, Date.now() - DAY),
  ])
  const latest = photo.results[0]
  return {
    id, name: user.name, avatar: user.avatar ?? undefined, timeZone: user.time_zone,
    goal: goals.results.at(-1)?.goal ?? 3, goals: goals.results, days: workouts.results.map(w => w.day),
    photo: latest && user.share_photos ? { src: latest.photo_url, at: new Date(latest.photo_at).toISOString() } : undefined,
  }
}

async function state(env: Env, ctx: ExecutionContext, user: User | null) {
  const configured = !!(env.HEVY_CLIENT_ID && env.HEVY_CLIENT_SECRET)
  if (!user) return json({ configured, me: null, friends: [] })
  if (!user.disconnected_at) {
    const update = () => sync(env, user.id).catch(e => console.error(e instanceof Error ? e.message : 'Sync failed'))
    if (user.synced_at === null) await update()
    else if (user.synced_at < Date.now() - 5 * MINUTE) ctx.waitUntil(update())
  }
  const { results } = await env.DB.prepare(`SELECT users.*, partners.id AS pair, partners.since FROM partners
    JOIN users ON users.id = CASE WHEN partners.a = ?1 THEN partners.b ELSE partners.a END WHERE partners.a = ?1 OR partners.b = ?1`)
    .bind(user.id).all<User & { pair: string; since: number }>()
  const [me, ...friends] = await Promise.all([
    member(env, user, 'you'),
    // Friends are known by the partnership, so nobody's Hevy id is passed around.
    ...results.map(async (f): Promise<Friend> => ({ ...await member(env, f, f.pair), since: new Date(f.since).toISOString(), paused: !!f.disconnected_at })),
  ])
  const current = await getUser(env.DB, user.id)
  return json({ configured, me, friends, isSetUp: !!me.goals!.length, sharePhotos: !!user.share_photos, disconnected: !!current?.disconnected_at })
}

// Changes

async function settings(env: Env, ctx: ExecutionContext, user: User, body: Record<string, unknown>) {
  const { goal, timeZone, sharePhotos } = body
  const writes: D1PreparedStatement[] = []
  if (goal !== undefined) {
    if (!Number.isInteger(goal) || (goal as number) < 1 || (goal as number) > 7) return fail(400, 'Pick 1 to 7 days.')
    // A new goal starts next Monday once someone is counting on you, so it can't rescue or end this week.
    const counts = await env.DB.prepare('SELECT (SELECT COUNT(*) FROM goals WHERE user_id = ?1) AS goals, (SELECT COUNT(*) FROM partners WHERE a = ?1 OR b = ?1) AS partners').bind(user.id).first<{ goals: number; partners: number }>()
    const monday = weekStart(dayNumber(new Date(), user.time_zone))
    const week = counts!.goals && counts!.partners ? monday + 7 : monday
    if (!counts!.partners) writes.push(env.DB.prepare('DELETE FROM goals WHERE user_id = ?').bind(user.id))
    writes.push(env.DB.prepare('INSERT OR REPLACE INTO goals (user_id, week, goal) VALUES (?, ?, ?)').bind(user.id, week, goal))
  }
  if (isTimeZone(timeZone)) writes.push(env.DB.prepare('UPDATE users SET time_zone = ? WHERE id = ?').bind(timeZone, user.id))
  if (typeof sharePhotos === 'boolean') {
    writes.push(env.DB.prepare('UPDATE users SET share_photos = ? WHERE id = ?').bind(+sharePhotos, user.id))
    if (!sharePhotos) writes.push(env.DB.prepare('UPDATE workouts SET photo_url = NULL, photo_at = NULL WHERE user_id = ?').bind(user.id))
    // Look at recent workouts again, now that their photos may be used.
    else if (!user.share_photos) writes.push(env.DB.prepare('UPDATE users SET synced_at = MIN(synced_at, ?) WHERE id = ?').bind(Date.now() - DAY, user.id))
  }
  if (writes.length) await env.DB.batch(writes)
  if (sharePhotos === true && !user.share_photos) ctx.waitUntil(sync(env, user.id).catch(() => {}))
  return json({ ok: true })
}

const findInvite = (env: Env, code: string) =>
  env.DB.prepare('SELECT users.id, users.name, users.avatar FROM invites JOIN users ON users.id = invites.user_id WHERE code = ? AND expires > ?').bind(code, Date.now()).first<{ id: string; name: string; avatar: string | null }>()

async function join(env: Env, user: User, code: unknown) {
  const from = isCode(code) && await findInvite(env, code)
  if (!from) return fail(404, 'This invite has expired or was already used.')
  if (from.id === user.id) return fail(400, 'This is your own invite. Send it to a friend.')
  if (!await env.DB.prepare('SELECT 1 FROM goals WHERE user_id = ?').bind(user.id).first()) return fail(400, 'Pick your weekly goal first.')
  for (const id of [user.id, from.id]) {
    const { n } = (await env.DB.prepare('SELECT COUNT(*) AS n FROM partners WHERE a = ?1 OR b = ?1').bind(id).first<{ n: number }>())!
    if (n >= MAX_PARTNERS) return fail(400, `You can each have up to ${MAX_PARTNERS} partners.`)
  }
  // Each link works once. Whoever deletes it first gets it.
  const used = await env.DB.prepare('DELETE FROM invites WHERE code = ?').bind(code).run()
  if (!used.meta.changes) return fail(404, 'This invite has expired or was already used.')
  const [a, b] = [user.id, from.id].sort()
  await env.DB.prepare('INSERT OR IGNORE INTO partners (id, a, b, since) VALUES (?, ?, ?, ?)').bind(random(), a, b, Date.now()).run()
  return json({ ok: true, name: from.name })
}

async function api(request: Request, url: URL, env: Env, ctx: ExecutionContext) {
  const route = `${request.method} ${url.pathname}`
  const user = await sessionUser(request, env)
  if (route === 'GET /api/state') return state(env, ctx, user)
  if (request.method === 'GET' && url.pathname.startsWith('/api/invites/')) {
    const code = url.pathname.slice(13)
    const from = isCode(code) && await findInvite(env, code)
    return from ? json({ name: from.name, avatar: from.avatar, own: from.id === user?.id }) : fail(404, 'This invite has expired or was already used.')
  }
  if (request.method !== 'POST') return fail(404, 'Not found')
  // Only our own pages may make changes.
  if (request.headers.get('origin') !== url.origin) return fail(403, 'Not allowed')
  if (!user) return fail(401, 'Log in with Hevy first.')
  const body = await request.json<Record<string, unknown>>().catch(() => null) ?? {}

  switch (route) {
    case 'POST /api/settings': return settings(env, ctx, user, body)
    case 'POST /api/invites': {
      const code = random()
      await env.DB.prepare('INSERT INTO invites (code, user_id, expires) VALUES (?, ?, ?)').bind(code, user.id, Date.now() + INVITE_DAYS * DAY).run()
      return json({ url: `${url.origin}/join/${code}` })
    }
    case 'POST /api/join': return join(env, user, body.code)
    case 'POST /api/leave':
      await env.DB.prepare('DELETE FROM partners WHERE id = ?1 AND (a = ?2 OR b = ?2)').bind(String(body.id), user.id).run()
      return json({ ok: true })
    case 'POST /api/logout':
      await env.DB.prepare('DELETE FROM sessions WHERE hash = ?').bind(await sha256(readCookie(request, 'session')!)).run()
      return json({ ok: true })
    case 'POST /api/delete':
      await deleteUser(env.DB, user.id)
      return json({ ok: true })
  }
  return fail(404, 'Not found')
}

/** Hevy calls this when someone saves a workout. It wants a 200 within 5 seconds, so the work happens after. */
async function webhook(request: Request, env: Env, ctx: ExecutionContext) {
  const body = await request.arrayBuffer()
  if (!await isFromHevy(body, request.headers.get('hevy-signature'), env.HEVY_CLIENT_SECRET!)) return fail(401, 'Bad signature')
  const event = JSON.parse(new TextDecoder().decode(body)) as { type?: string; workoutId?: string; userId?: string }
  if (event.type === 'workout.created' && event.userId && event.workoutId)
    // The regular sync picks up anything that fails here.
    ctx.waitUntil(addWorkout(env, event.userId, event.workoutId).catch(e => console.error(e instanceof Error ? e.message : 'Webhook failed')))
  return new Response('OK')
}

export default {
  async fetch(request, env, ctx) {
    const url = new URL(request.url)
    const needsHevy = url.pathname.startsWith('/auth/') || url.pathname === '/hevy-webhook'
    if (needsHevy && !(env.HEVY_CLIENT_ID && env.HEVY_CLIENT_SECRET)) return fail(503, "Hevy login isn't set up yet.")
    try {
      await prepare(env.DB)
      if (request.method === 'GET' && url.pathname === '/auth/hevy') return login(url, env)
      if (request.method === 'GET' && url.pathname === '/auth/callback') return await callback(request, url, env)
      if (request.method === 'POST' && url.pathname === '/hevy-webhook') return await webhook(request, env, ctx)
      if (url.pathname.startsWith('/api/')) return await api(request, url, env, ctx)
      return fail(404, 'Not found')
    } catch (e) {
      console.error(e instanceof Error ? e.message : 'Unexpected error')
      return fail(500, 'Something went wrong. Try again.')
    }
  },

  /** Catches edits, deletions and missed messages, and clears out what has expired. */
  async scheduled(_event, env) {
    await prepare(env.DB)
    const now = Date.now()
    await env.DB.batch([
      env.DB.prepare('UPDATE workouts SET photo_url = NULL, photo_at = NULL WHERE photo_at < ?').bind(now - DAY),
      env.DB.prepare('DELETE FROM sessions WHERE expires < ?').bind(now),
      env.DB.prepare('DELETE FROM invites WHERE expires < ?').bind(now),
    ])
    const gone = await env.DB.prepare('SELECT id FROM users WHERE disconnected_at < ? LIMIT 20').bind(now - 7 * DAY).all<{ id: string }>()
    for (const { id } of gone.results) await deleteUser(env.DB, id)
    if (!env.HEVY_CLIENT_ID || !env.HEVY_CLIENT_SECRET) return
    const stale = await env.DB.prepare('SELECT id FROM users WHERE refresh_token IS NOT NULL AND checked_at < ? ORDER BY checked_at LIMIT 10').bind(now - 60 * MINUTE).all<{ id: string }>()
    for (const { id } of stale.results) await sync(env, id).catch(e => console.error(e instanceof Error ? e.message : 'Sync failed'))
  },
} satisfies ExportedHandler<Env>
