import { dayNumber, workoutMinutes, workoutVolume, type Member } from './scoring.ts'

// A head-to-head match between two members, in three rounds.

export type Period = 'week' | 'month'
export type RoundKey = 'days' | 'time' | 'volume'
export type Round = {
  key: RoundKey
  mine: number
  theirs: number
  /** 1 if I'm ahead, -1 if they are, 0 if level. */
  winner: number
}
export type Match = { rounds: Round[]; mine: number; theirs: number }

/** Whole numbers, so nobody wins a round by a margin the screen doesn't show. */
function totals(member: Member, period: Period, now: Date): Record<RoundKey, number> {
  const today = dayNumber(now, member.timeZone)
  const from = period === 'week' ? today - ((today + 3) % 7) : today - 29
  const inPeriod = member.workouts.filter(w => {
    const day = dayNumber(w.start_time, member.timeZone)
    return day >= from && day <= today
  })
  return {
    days: new Set(inPeriod.map(w => dayNumber(w.start_time, member.timeZone))).size,
    time: Math.round(inPeriod.reduce((sum, w) => sum + workoutMinutes(w), 0)),
    volume: Math.round(inPeriod.reduce((sum, w) => sum + workoutVolume(w), 0)),
  }
}

export function compare(me: Member, them: Member, period: Period, now: Date): Match {
  const a = totals(me, period, now)
  const b = totals(them, period, now)
  const rounds = (['days', 'time', 'volume'] as const).map(key => ({ key, mine: a[key], theirs: b[key], winner: Math.sign(a[key] - b[key]) }))
  return { rounds, mine: rounds.filter(r => r.winner > 0).length, theirs: rounds.filter(r => r.winner < 0).length }
}
