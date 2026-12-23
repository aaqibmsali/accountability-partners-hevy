import test, { after, before } from 'node:test'
import assert from 'node:assert/strict'
import { startHevy } from './hevy.ts'
import { browser, startApp } from './server.ts'
import { getStreak, getWeek } from '../src/lib/streaks.ts'

const DAY = 86_400_000
const now = Date.now()
const ago = (days: number) => new Date(now - days * DAY)
const PHOTO = 'https://example.com/photo.jpg'

let hevy: Awaited<ReturnType<typeof startHevy>>
let app: Awaited<ReturnType<typeof startApp>>
before(async () => { hevy = await startHevy(); app = await startApp(hevy.url) })
after(async () => { await app?.close(); hevy?.close() })

async function login(userId: string, to = '/auth/hevy?tz=UTC') {
  const b = browser(app.url)
  hevy.loggingInAs = userId
  const { at } = await b.visit(to)
  return { ...b, at }
}
async function until(check: () => Promise<boolean>) {
  for (let i = 0; i < 50; i++) { if (await check()) return; await new Promise(r => setTimeout(r, 100)) }
  assert.fail('Timed out')
}
async function pair(goal = 1) {
  const [annId, benId] = [hevy.addPerson('ann'), hevy.addPerson('ben')]
  hevy.addWorkout(annId, ago(0))
  const ann = await login(annId)
  await ann.post('/api/settings', { goal })
  const { url } = await ann.post('/api/invites')
  const code = url.split('/').at(-1)
  const ben = await login(benId, `/auth/hevy?tz=UTC&join=${code}`)
  await ben.post('/api/settings', { goal: 1 })
  const joined = await ben.post('/api/join', { code })
  return { ann, ben, annId, benId, code, joined }
}
const streakOf = (s: any) => getStreak(getWeek(s.me, new Date()), s.friends[0], new Date())

test('logging in brings in training days, and nothing about the training', async () => {
  const id = hevy.addPerson('mia')
  for (let i = 0; i < 25; i++) hevy.addWorkout(id, ago(i))
  hevy.addWorkout(id, ago(0))
  const mia = await login(id)
  assert.equal(mia.at, '/')
  const s = await mia.state()
  assert.equal(s.me.name, 'mia')
  assert.equal(s.me.days.length, 25)
  assert.equal(s.isSetUp, false)
  assert.doesNotMatch(JSON.stringify(s), /Secret plan|Bench|token/)
  assert.ok(!JSON.stringify(s).includes(id))
})

test('a workout in the evening counts on the day it was where they live', async () => {
  const id = hevy.addPerson('kai')
  hevy.addWorkout(id, new Date(`${ago(3).toISOString().slice(0, 10)}T20:00:00Z`))
  const kai = await login(id, '/auth/hevy?tz=Asia/Kolkata')
  assert.deepEqual((await kai.state()).me.days, [Math.floor(ago(3).getTime() / DAY) + 1])
})

test('declining or faking a login gets nobody in', async () => {
  hevy.decline = true
  const b = await login(hevy.addPerson('no'))
  hevy.decline = false
  assert.equal(b.at, '/?login=declined')
  assert.equal((await b.state()).me, null)
  const forged = await browser(app.url).visit('/auth/callback?code=x&state=y')
  assert.equal(forged.at, '/?login=expired')
})

test('an invite makes a shared streak, once', async () => {
  const { ann, ben, code, joined } = await pair()
  assert.equal(joined.name, 'ann')
  // Checked by person, because on a Sunday the streak is already about to end.
  const [hers, his] = [streakOf(await ann.state()), streakOf(await ben.state())]
  assert.deepEqual([hers.me.status, hers.them.needed], ['hit', 1])
  assert.deepEqual([his.them.status, his.me.needed], ['hit', 1])
  const cat = await login(hevy.addPerson('cat'))
  await cat.post('/api/settings', { goal: 2 })
  assert.equal((await cat.post('/api/join', { code })).status, 404)
  const own = (await cat.post('/api/invites')).url.split('/').at(-1)
  assert.equal((await cat.post('/api/join', { code: own })).status, 400)
})

test('saving a workout in Hevy grows the streak', async () => {
  const { ann, benId } = await pair()
  const workout = hevy.addWorkout(benId, ago(0))
  assert.equal((await hevy.webhook(app.url, benId, workout, 'wrong-secret')).status, 401)
  assert.equal(streakOf(await ann.state()).them.needed, 1)
  // Hevy can send the same message twice.
  assert.equal((await hevy.webhook(app.url, benId, workout)).status, 200)
  assert.equal((await hevy.webhook(app.url, benId, workout)).status, 200)
  await until(async () => streakOf(await ann.state()).state === 'kept')
  assert.equal(streakOf(await ann.state()).weeks, 1)
})

test('photos are shared only when turned on', async () => {
  const { ann, ben, benId } = await pair()
  await hevy.webhook(app.url, benId, hevy.addWorkout(benId, ago(0), PHOTO))
  await until(async () => (await ann.state()).friends[0].days.length === 1)
  assert.equal((await ann.state()).friends[0].photo, undefined)
  await ben.post('/api/settings', { sharePhotos: true })
  await until(async () => (await ann.state()).friends[0].photo?.src === PHOTO)
  await ben.post('/api/settings', { sharePhotos: false })
  assert.equal((await ann.state()).friends[0].photo, undefined)
})

test('a new goal waits for Monday once someone counts on you', async () => {
  const { ann } = await pair(3)
  await ann.post('/api/settings', { goal: 1 })
  const { me } = await ann.state()
  assert.equal(getWeek(me, new Date()).member.goal, 3)
  assert.equal(getWeek(me, new Date(now + 7 * DAY)).member.goal, 1)
  assert.equal((await ann.post('/api/settings', { goal: 9 })).status, 400)
})

test('expired tokens are refreshed once, even with several requests at a time', async () => {
  const id = hevy.addPerson('eve')
  hevy.expiresIn = 1
  const eve = await login(id)
  hevy.expiresIn = 3600
  hevy.refreshes = 0
  const workouts = [ago(0), ago(1), ago(2), ago(3)].map(d => hevy.addWorkout(id, d))
  await Promise.all(workouts.map(w => hevy.webhook(app.url, id, w)))
  await until(async () => (await eve.state()).me.days.length === 4)
  assert.equal(hevy.refreshes, 1)
})

test('an outage at Hevy loses nothing', async () => {
  const id = hevy.addPerson('oli')
  hevy.addWorkout(id, ago(1))
  hevy.expiresIn = 1
  const oli = await login(id)
  hevy.expiresIn = 3600
  hevy.down = true
  await hevy.webhook(app.url, id, hevy.addWorkout(id, ago(0)))
  await new Promise(r => setTimeout(r, 300))
  hevy.down = false
  const s = await oli.state()
  assert.equal(s.me.days.length, 1)
  assert.equal(s.disconnected, false)
})

test('disconnecting in Hevy deletes the workouts and pauses the streak, and logging in brings it back', async () => {
  hevy.expiresIn = 1
  const { ann, benId } = await pair()
  hevy.expiresIn = 3600
  hevy.revoke(benId)
  await hevy.webhook(app.url, benId, hevy.addWorkout(benId, ago(0)))
  await until(async () => (await ann.state()).friends[0].paused)
  const s = await ann.state()
  assert.deepEqual(s.friends[0].days, [])
  assert.equal(streakOf(s).state, 'paused')
  await login(benId)
  assert.equal(streakOf(await ann.state()).state, 'kept')
})

test('ending a partnership or deleting an account removes it for both', async () => {
  const one = await pair()
  const cat = await login(hevy.addPerson('cat'))
  const { id } = (await one.ann.state()).friends[0]
  await cat.post('/api/leave', { id })
  assert.equal((await one.ann.state()).friends.length, 1)
  await one.ann.post('/api/leave', { id })
  assert.equal((await one.ben.state()).friends.length, 0)

  const two = await pair()
  assert.equal((await two.ben.post('/api/delete')).status, 200)
  assert.equal((await two.ben.state()).me, null)
  assert.equal((await two.ann.state()).friends.length, 0)
})

test('other websites cannot make changes', async () => {
  const { ann } = await pair()
  assert.equal((await ann.post('/api/delete', {}, 'https://evil.example')).status, 403)
  assert.equal((await browser(app.url).post('/api/invites')).status, 401)
})

test('the regular check runs, and nothing private is logged', async () => {
  assert.equal((await fetch(`${app.url}/cdn-cgi/handler/scheduled`)).status, 200)
  assert.doesNotMatch(app.log(), /test-secret|refresh_token=|Bench/)
})
