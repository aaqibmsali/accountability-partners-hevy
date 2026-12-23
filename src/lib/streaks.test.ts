import test from 'node:test'
import assert from 'node:assert/strict'
import { byUrgency, dayNumber, getStreak, getWeek, type Friend } from './streaks.ts'

const person = (goal: number, starts: string[], timeZone = 'UTC', since = '2026-01-01T00:00:00Z'): Friend =>
  ({ id: 'x', name: 'x', goal, timeZone, since, days: starts.map(s => dayNumber(s, timeZone)) })

// Monday 14 December 2026 starts the test week.
const thursday = new Date('2026-12-17T18:00:00Z')
const lastWeek = '2026-12-08T10:00:00Z'
const weekBefore = '2026-12-01T10:00:00Z'
const monday = '2026-12-14T10:00:00Z'
const streak = (me: Friend, them: Friend, now = thursday) => getStreak(getWeek(me, now), them, now)

test('two workouts in one day count as one day', () => {
  const w = getWeek(person(3, ['2026-12-14T07:00:00Z', '2026-12-14T18:00:00Z', '2026-12-16T07:00:00Z']), thursday)
  assert.equal(w.days, 2)
  assert.deepEqual(w.trained, [true, false, true, false, false, false, false])
})

test('status reflects the days left, including today if not yet trained', () => {
  const status = (goal: number, starts: string[] = []) => getWeek(person(goal, starts), thursday).status
  assert.equal(status(3), 'on-track')
  assert.equal(status(4), 'at-risk')
  assert.equal(status(5), 'missed')
  assert.equal(status(5, ['2026-12-17T07:00:00Z']), 'missed')
  assert.equal(status(1, ['2026-12-17T07:00:00Z']), 'hit')
})

test("weeks follow each person's own time zone", () => {
  // Sunday evening in UTC is already Monday in India.
  assert.equal(getWeek(person(1, ['2026-12-13T20:00:00Z'], 'Asia/Kolkata'), thursday).days, 1)
  assert.equal(getWeek(person(1, ['2026-12-13T20:00:00Z']), thursday).days, 0)
})

test('only weeks you both hit your goals count', () => {
  assert.equal(streak(person(1, [weekBefore, lastWeek]), person(1, [weekBefore, lastWeek])).weeks, 2)
  assert.equal(streak(person(1, [weekBefore, lastWeek]), person(1, [lastWeek])).weeks, 1)
  assert.equal(streak(person(1, [weekBefore, lastWeek]), person(1, [weekBefore])).weeks, 0)
})

test('this week adds to the streak only once both are done', () => {
  const done = person(1, [lastWeek, monday])
  const notYet = person(1, [lastWeek])
  assert.deepEqual([streak(done, done).weeks, streak(done, done).state], [2, 'kept'])
  assert.deepEqual([streak(done, notYet).weeks, streak(done, notYet).state], [1, 'their-turn'])
  assert.deepEqual([streak(notYet, done).weeks, streak(notYet, done).state], [1, 'your-turn'])
})

test('either person can put the streak at risk or end it', () => {
  const past = ['2026-12-07T10:00:00Z', '2026-12-08T10:00:00Z', '2026-12-09T10:00:00Z', '2026-12-10T10:00:00Z', '2026-12-11T10:00:00Z']
  const fine = person(1, [lastWeek])
  assert.deepEqual([streak(fine, person(4, past)).weeks, streak(fine, person(4, past)).state], [1, 'expiring'])
  assert.equal(streak(person(4, past), fine).state, 'expiring')
  assert.deepEqual([streak(fine, person(5, past)).weeks, streak(fine, person(5, past)).state], [0, 'ended'])
})

test('weeks before you became partners do not count', () => {
  const me = person(1, [weekBefore, lastWeek])
  assert.equal(streak(me, person(1, [weekBefore, lastWeek], 'UTC', '2026-12-09T10:00:00Z')).weeks, 1)
  assert.equal(streak(me, person(1, [weekBefore, lastWeek], 'UTC', monday)).weeks, 0)
})

test('streaks survive a daylight saving change', () => {
  const p = person(1, ['2026-10-21T12:00:00Z', '2026-10-28T12:00:00Z', '2026-11-04T12:00:00Z'], 'America/New_York')
  assert.equal(streak(p, p, new Date('2026-11-05T12:00:00Z')).weeks, 3)
})

test('streaks about to end come first', () => {
  const me = person(2, [lastWeek, monday])
  const list = [person(1, [monday]), person(4, []), person(3, [])].map(f => streak(me, f))
  assert.deepEqual(list.sort(byUrgency).map(s => s.state), ['expiring', 'your-turn', 'open'])
})

test('a new goal leaves past weeks alone', () => {
  const week = dayNumber(monday, 'UTC')
  const me = { ...person(4, [weekBefore, lastWeek, monday]), goals: [{ week: week - 70, goal: 1 }, { week, goal: 4 }] }
  assert.equal(getWeek(me, thursday).member.goal, 4)
  assert.equal(streak(me, person(1, [weekBefore, lastWeek])).weeks, 2)
})

test('a streak pauses while a partner is disconnected', () => {
  const me = person(1, [lastWeek, monday])
  assert.deepEqual([streak(me, { ...me, days: [], paused: true }).state, streak(me, { ...me, paused: true }).weeks], ['paused', 0])
})
