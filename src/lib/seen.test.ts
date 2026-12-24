import test from 'node:test'
import assert from 'node:assert/strict'
import { grownSince } from './seen.ts'
import type { Streak } from './streaks.ts'

const streak = (id: string, weeks: number, state = 'kept') => ({ weeks, state, them: { member: { id } } }) as Streak

test('celebrates only streaks that grew since last time', () => {
  const now = [streak('a', 3), streak('b', 2), streak('new', 1), streak('c', 5, 'open')]
  assert.deepEqual(grownSince(now, { a: 2, b: 2, c: 4 }).map(s => s.them.member.id), ['a', 'new'])
  assert.deepEqual(grownSince(now, null), [])
})
