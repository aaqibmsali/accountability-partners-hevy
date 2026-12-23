import test from 'node:test'
import assert from 'node:assert/strict'
import { freshPhoto, photoAge } from './photos.ts'
import type { Member } from './streaks.ts'

const now = new Date('2026-12-17T18:00:00Z')
const member = (at?: string): Member =>
  ({ id: 'x', name: 'x', goal: 3, timeZone: 'UTC', workouts: [], photo: at ? { src: 'a.jpg', at } : undefined })

test('partners can see a photo for 24 hours', () => {
  assert.ok(freshPhoto(member('2026-12-17T18:00:00Z'), now))
  assert.ok(freshPhoto(member('2026-12-16T18:00:01Z'), now))
  assert.equal(freshPhoto(member('2026-12-16T18:00:00Z'), now), undefined)
  assert.equal(freshPhoto(member(), now), undefined)
})

test('photo age reads in whole hours', () => {
  assert.equal(photoAge({ src: '', at: '2026-12-17T17:20:00Z' }, now), 'Just now')
  assert.equal(photoAge({ src: '', at: '2026-12-17T07:48:00Z' }, now), '10h ago')
})
