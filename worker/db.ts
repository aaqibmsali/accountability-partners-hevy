// Everything we store. Created on first use, so there's no separate setup step.
const SCHEMA = [
  `CREATE TABLE IF NOT EXISTS users (
    id TEXT PRIMARY KEY, name TEXT NOT NULL, avatar TEXT, time_zone TEXT NOT NULL, share_photos INTEGER NOT NULL DEFAULT 0,
    access_token TEXT, access_expires INTEGER NOT NULL DEFAULT 0, refresh_token TEXT, refresh_lock INTEGER NOT NULL DEFAULT 0,
    synced_at INTEGER, checked_at INTEGER NOT NULL DEFAULT 0, disconnected_at INTEGER)`,
  `CREATE TABLE IF NOT EXISTS goals (user_id TEXT NOT NULL, week INTEGER NOT NULL, goal INTEGER NOT NULL, PRIMARY KEY (user_id, week))`,
  // Only the day of each workout, never the exercises. photo_url is cleared after a day.
  `CREATE TABLE IF NOT EXISTS workouts (id TEXT NOT NULL, user_id TEXT NOT NULL, day INTEGER NOT NULL, photo_url TEXT, photo_at INTEGER, PRIMARY KEY (user_id, id))`,
  // Two people, stored once with the smaller id first.
  `CREATE TABLE IF NOT EXISTS partners (id TEXT PRIMARY KEY, a TEXT NOT NULL, b TEXT NOT NULL, since INTEGER NOT NULL, UNIQUE (a, b))`,
  `CREATE INDEX IF NOT EXISTS partners_b ON partners (b)`,
  `CREATE TABLE IF NOT EXISTS invites (code TEXT PRIMARY KEY, user_id TEXT NOT NULL, expires INTEGER NOT NULL)`,
  `CREATE TABLE IF NOT EXISTS sessions (hash TEXT PRIMARY KEY, user_id TEXT NOT NULL, expires INTEGER NOT NULL)`,
]

export type User = {
  id: string; name: string; avatar: string | null; time_zone: string; share_photos: number
  access_token: string | null; access_expires: number; refresh_token: string | null
  synced_at: number | null; disconnected_at: number | null
}

let ready: Promise<unknown> | undefined
export async function prepare(db: D1Database) {
  ready ??= db.batch(SCHEMA.map(s => db.prepare(s)))
  try { await ready } catch (e) { ready = undefined; throw e }
}

export const getUser = (db: D1Database, id: string) => db.prepare('SELECT * FROM users WHERE id = ?').bind(id).first<User>()

/** Everything about a person, including their streaks with others. */
export async function deleteUser(db: D1Database, id: string) {
  await db.batch([
    db.prepare('DELETE FROM partners WHERE a = ?1 OR b = ?1').bind(id),
    ...['goals', 'workouts', 'invites', 'sessions'].map(t => db.prepare(`DELETE FROM ${t} WHERE user_id = ?`).bind(id)),
    db.prepare('DELETE FROM users WHERE id = ?').bind(id),
  ])
}

/** They removed us in Hevy. Workout data and tokens go now, the rest after a week unless they come back. */
export async function disconnectUser(db: D1Database, id: string) {
  await db.batch([
    db.prepare('DELETE FROM workouts WHERE user_id = ?').bind(id),
    db.prepare('UPDATE users SET avatar = NULL, access_token = NULL, refresh_token = NULL, synced_at = NULL, disconnected_at = ? WHERE id = ?').bind(Date.now(), id),
  ])
}
