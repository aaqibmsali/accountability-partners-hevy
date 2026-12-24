import type { Streak } from './streaks.ts'

/**
 * Streaks that grew since this device last looked, given the weeks it remembers.
 * Remembering nothing means a new device, so there's nothing to celebrate yet.
 */
export function grownSince(streaks: Streak[], seen: Record<string, number> | null): Streak[] {
  return seen ? streaks.filter(s => s.state === 'kept' && s.weeks > (seen[s.them.member.id] ?? 0)) : []
}

const KEY = 'weeks-seen'

/** Returns what grew, and remembers today's numbers for next time. */
export function takeGrown(streaks: Streak[]): Streak[] {
  try {
    const saved = localStorage.getItem(KEY)
    localStorage.setItem(KEY, JSON.stringify(Object.fromEntries(streaks.map(s => [s.them.member.id, s.weeks]))))
    return grownSince(streaks, saved ? JSON.parse(saved) : null)
  } catch { return [] }
}
