import test from 'node:test'
import assert from 'node:assert/strict'
import { getStanding, rank, workoutVolume, type Member, type Workout } from './scoring.ts'

const workout = (start: string, minutes = 60, sets: Workout['exercises'][0]['sets'] = []): Workout => ({
  id: start, title: 'Session', start_time: start,
  end_time: new Date(Date.parse(start) + minutes * 60_000).toISOString(),
  exercises: [{ title: 'Bench Press', sets }],
})
const member = (goal: number, starts: string[], timeZone = 'UTC', name = 'a'): Member =>
  ({ id: name, name, goal, timeZone, workouts: starts.map(s => workout(s)) })

// Monday 14 December 2026 starts the test week.
const thursday = new Date('2026-12-17T18:00:00Z')

test('two workouts in one day count as one day', () => {
  const s = getStanding(member(3, ['2026-12-14T07:00:00Z', '2026-12-14T18:00:00Z', '2026-12-16T07:00:00Z']), thursday)
  assert.equal(s.days, 2)
  assert.deepEqual(s.trained, [true, false, true, false, false, false, false])
})

test('an unfinished week does not break the streak, and adds to it once hit', () => {
  const past = ['2026-12-01T10:00:00Z', '2026-12-03T10:00:00Z', '2026-12-08T10:00:00Z', '2026-12-13T10:00:00Z']
  assert.equal(getStanding(member(2, past), thursday).streak, 2)
  assert.equal(getStanding(member(2, [...past, '2026-12-14T10:00:00Z', '2026-12-15T10:00:00Z']), thursday).streak, 3)
})

test('a missed week ends the streak', () => {
  assert.equal(getStanding(member(1, ['2026-11-24T10:00:00Z', '2026-12-09T10:00:00Z']), thursday).streak, 1)
})

test('status reflects the days left, including today if not yet trained', () => {
  assert.equal(getStanding(member(3, []), thursday).status, 'on-track')
  assert.equal(getStanding(member(4, []), thursday).status, 'at-risk')
  assert.equal(getStanding(member(5, []), thursday).status, 'missed')
  assert.equal(getStanding(member(5, ['2026-12-17T07:00:00Z']), thursday).status, 'missed')
  assert.equal(getStanding(member(1, ['2026-12-17T07:00:00Z']), thursday).status, 'hit')
})

test("weeks follow the member's own time zone", () => {
  // Sunday evening in UTC is already Monday in India.
  const starts = ['2026-12-13T20:00:00Z']
  assert.equal(getStanding(member(1, starts, 'Asia/Kolkata'), thursday).days, 1)
  assert.equal(getStanding(member(1, starts, 'UTC'), thursday).days, 0)
})

test('streaks survive a daylight saving change', () => {
  const starts = ['2026-10-21T12:00:00Z', '2026-10-28T12:00:00Z', '2026-11-04T12:00:00Z']
  assert.equal(getStanding(member(1, starts, 'America/New_York'), new Date('2026-11-05T12:00:00Z')).streak, 3)
})

test('volume skips warm-ups and sets with no weight', () => {
  assert.equal(workoutVolume(workout('2026-12-14T07:00:00Z', 60, [
    { type: 'warmup', weight_kg: 40, reps: 10 },
    { type: 'normal', weight_kg: 80, reps: 5 },
    { type: 'normal', weight_kg: null, reps: 12 },
  ])), 400)
})

test('ties on days go to whoever trained longer', () => {
  const a = member(3, ['2026-12-14T07:00:00Z'], 'UTC', 'a')
  const b = { ...member(3, [], 'UTC', 'b'), workouts: [workout('2026-12-15T07:00:00Z', 90)] }
  assert.deepEqual(rank([a, b].map(m => getStanding(m, thursday)), 'days').map(s => s.member.name), ['b', 'a'])
})
