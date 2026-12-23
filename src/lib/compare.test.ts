import test from 'node:test'
import assert from 'node:assert/strict'
import { compare } from './compare.ts'
import type { Member } from './scoring.ts'

const member = (name: string, sessions: [start: string, minutes: number, kg: number][]): Member => ({
  id: name, name, goal: 3, timeZone: 'UTC',
  workouts: sessions.map(([start, minutes, kg]) => ({
    id: start, title: 'Session', start_time: start, end_time: new Date(Date.parse(start) + minutes * 60_000).toISOString(),
    exercises: [{ title: 'Lift', sets: [{ type: 'normal', weight_kg: kg, reps: 10 }] }],
  })),
})
const thursday = new Date('2026-12-17T18:00:00Z')

test('counts the rounds each side wins this week', () => {
  const me = member('me', [['2026-12-14T07:00:00Z', 90, 50]])
  const them = member('them', [['2026-12-14T07:00:00Z', 30, 40], ['2026-12-15T07:00:00Z', 30, 40]])
  const match = compare(me, them, 'week', thursday)
  assert.deepEqual(match.rounds.map(r => r.winner), [-1, 1, -1])
  assert.equal(match.mine, 1)
  assert.equal(match.theirs, 2)
})

test('a level round goes to nobody', () => {
  const me = member('me', [['2026-12-14T07:00:00Z', 60, 50]])
  assert.deepEqual(compare(me, me, 'week', thursday), {
    rounds: [{ key: 'days', mine: 1, theirs: 1, winner: 0 }, { key: 'time', mine: 60, theirs: 60, winner: 0 }, { key: 'volume', mine: 500, theirs: 500, winner: 0 }],
    mine: 0, theirs: 0,
  })
})

test('the month is the last 30 days, today included', () => {
  const me = member('me', [['2026-11-17T07:00:00Z', 60, 50], ['2026-11-18T07:00:00Z', 60, 50], ['2026-12-17T07:00:00Z', 60, 50]])
  assert.equal(compare(me, member('them', []), 'month', thursday).rounds[0].mine, 2)
})
