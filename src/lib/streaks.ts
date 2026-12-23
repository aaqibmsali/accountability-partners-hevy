// Shared streaks from Hevy workouts. Pure: no DOM, no network.
// A streak belongs to two people. It grows each week they both hit their own goal, and ends when either misses.

/** The parts of a workout from Hevy's `GET /v1/workouts` that we use. Only when, never what or how heavy. */
export type Workout = { id: string; title: string; start_time: string }

/** One instant photo from a workout, kept by us rather than Hevy. */
export type Photo = { src: string; at: string }

export type Member = {
  id: string
  name: string
  avatar?: string
  photo?: Photo
  /** Training days per week this person has committed to, 1 to 7. */
  goal: number
  /** IANA zone. Each person's week starts on their own Monday. */
  timeZone: string
  workouts: Workout[]
}

export type Friend = Member & {
  /** When you became partners. Weeks before this one don't count. */
  since: string
}

/**
 * hit: goal reached. on-track: reachable with a rest day to spare.
 * at-risk: only reachable by training every day left. missed: out of reach.
 */
export type Status = 'hit' | 'on-track' | 'at-risk' | 'missed'

export type Week = {
  member: Member
  /** This week's Monday, as a day number. */
  monday: number
  /** 0 = Monday. */
  today: number
  /** Monday to Sunday. */
  trained: boolean[]
  days: number
  /** Days still to train to reach the goal. */
  needed: number
  status: Status
  /** Every day trained, as day numbers. */
  trainedDays: Set<number>
  /** Mondays of the weeks the goal was hit. */
  hitWeeks: Set<number>
}

const formatters = new Map<string, Intl.DateTimeFormat>()

/** Calendar day in `timeZone`, as whole days since 1970-01-01. Unaffected by DST. */
export function dayNumber(time: string | Date, timeZone: string): number {
  let format = formatters.get(timeZone)
  if (!format) {
    format = new Intl.DateTimeFormat('en-CA', { timeZone, year: 'numeric', month: '2-digit', day: '2-digit' })
    formatters.set(timeZone, format)
  }
  return Date.parse(`${format.format(new Date(time))}T00:00:00Z`) / 86_400_000
}

/** 0 = Monday. 1970-01-01 was a Thursday. */
export const weekday = (day: number) => (day + 3) % 7
const weekStart = (day: number) => day - weekday(day)

export function getWeek(member: Member, now: Date): Week {
  const { goal, timeZone } = member
  const todayNumber = dayNumber(now, timeZone)
  const monday = weekStart(todayNumber)
  const today = weekday(todayNumber)

  // A set, so two sessions in one day are still one day of showing up.
  const trainedDays = new Set(member.workouts.map(w => dayNumber(w.start_time, timeZone)).filter(d => d <= todayNumber))
  const perWeek = new Map<number, number>()
  for (const day of trainedDays) perWeek.set(weekStart(day), (perWeek.get(weekStart(day)) ?? 0) + 1)

  const days = perWeek.get(monday) ?? 0
  const needed = Math.max(0, goal - days)
  const daysLeft = 7 - today - (trainedDays.has(todayNumber) ? 1 : 0)
  return {
    member, monday, today, days, needed, trainedDays,
    trained: Array.from({ length: 7 }, (_, i) => trainedDays.has(monday + i)),
    status: !needed ? 'hit' : needed > daysLeft ? 'missed' : needed === daysLeft ? 'at-risk' : 'on-track',
    hitWeeks: new Set([...perWeek].filter(([, n]) => n >= goal).map(([week]) => week)),
  }
}

/**
 * kept: you both hit your goals. your-turn: they're done, you aren't. their-turn: the reverse.
 * open: both still to go. expiring: one of you must train every day left. ended: one of you can't make it.
 */
export type StreakState = 'kept' | 'your-turn' | 'their-turn' | 'open' | 'expiring' | 'ended'

export type Streak = { me: Week; them: Week; weeks: number; state: StreakState }

export function getStreak(me: Week, friend: Friend, now: Date): Streak {
  const them = getWeek(friend, now)
  const first = weekStart(dayNumber(friend.since, friend.timeZone))
  const either = (s: Status) => me.status === s || them.status === s
  const state: StreakState = either('missed') ? 'ended'
    : either('at-risk') ? 'expiring'
    : them.status === 'hit' ? (me.status === 'hit' ? 'kept' : 'your-turn')
    : me.status === 'hit' ? 'their-turn' : 'open'

  // This week only adds to the streak once you've both hit your goals.
  let weeks = state === 'kept' ? 1 : 0
  if (state !== 'ended')
    for (let week = me.monday - 7; week >= first && me.hitWeeks.has(week) && them.hitWeeks.has(week); week -= 7) weeks++
  return { me, them, weeks, state }
}

const URGENCY: StreakState[] = ['expiring', 'your-turn', 'open', 'their-turn', 'kept', 'ended']

/** What needs attention first, then the longest streaks. */
export const byUrgency = (a: Streak, b: Streak) =>
  URGENCY.indexOf(a.state) - URGENCY.indexOf(b.state) || b.weeks - a.weeks || a.them.member.name.localeCompare(b.them.member.name)
