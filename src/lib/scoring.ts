// Turns Hevy workouts into weekly standings and streaks. Pure: no DOM, no network.

/** The parts of a workout from Hevy's `GET /v1/workouts` that we use. */
export type Workout = {
  id: string
  title: string
  start_time: string
  end_time: string
  exercises: { title: string; sets: { type: string; weight_kg: number | null; reps: number | null }[] }[]
}

export type Member = {
  id: string
  name: string
  avatar?: string
  /** Training days per week this person has committed to, 1 to 7. */
  goal: number
  /** IANA zone. Each person's week starts on their own Monday. */
  timeZone: string
  workouts: Workout[]
}

export type Metric = 'days' | 'volume' | 'time'

/**
 * hit: goal reached. on-track: reachable with a rest day to spare.
 * at-risk: only reachable by training every day left. missed: out of reach.
 */
export type Status = 'hit' | 'on-track' | 'at-risk' | 'missed'

export type Standing = {
  member: Member
  /** This week's Monday, as a day number. */
  monday: number
  /** Every day trained, as day numbers. */
  trainedDays: Set<number>
  /** Monday to Sunday. */
  trained: boolean[]
  days: number
  volume: number
  minutes: number
  /** Weeks in a row the goal was hit. This week counts once it is hit. */
  streak: number
  status: Status
  /** 0 = Monday. */
  today: number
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

/** Warm-up sets don't count. */
export const workoutVolume = (w: Workout) =>
  w.exercises.reduce((sum, e) => sum + e.sets.reduce((s, set) =>
    set.type === 'warmup' ? s : s + (set.weight_kg ?? 0) * (set.reps ?? 0), 0), 0)

export const workoutMinutes = (w: Workout) =>
  Math.max(0, (Date.parse(w.end_time) - Date.parse(w.start_time)) / 60_000)

export function getStanding(member: Member, now: Date): Standing {
  const { goal, timeZone } = member
  const todayNumber = dayNumber(now, timeZone)
  const monday = weekStart(todayNumber)
  const today = weekday(todayNumber)

  // Days, not workouts: two sessions in one day is still one day of showing up.
  const daysByWeek = new Map<number, Set<number>>()
  const trainedDays = new Set<number>()
  let volume = 0
  let minutes = 0
  for (const w of member.workouts) {
    const day = dayNumber(w.start_time, timeZone)
    if (day > todayNumber) continue
    trainedDays.add(day)
    const week = weekStart(day)
    if (!daysByWeek.has(week)) daysByWeek.set(week, new Set())
    daysByWeek.get(week)!.add(weekday(day))
    if (week === monday) {
      volume += workoutVolume(w)
      minutes += workoutMinutes(w)
    }
  }

  const thisWeek = daysByWeek.get(monday) ?? new Set<number>()
  const days = thisWeek.size
  let streak = days >= goal ? 1 : 0
  for (let week = monday - 7; (daysByWeek.get(week)?.size ?? 0) >= goal; week -= 7) streak++

  const needed = goal - days
  const daysLeft = 7 - today - (thisWeek.has(today) ? 1 : 0)
  const status: Status = needed <= 0 ? 'hit' : needed > daysLeft ? 'missed' : needed === daysLeft ? 'at-risk' : 'on-track'

  return { member, monday, trainedDays, trained: Array.from({ length: 7 }, (_, i) => thisWeek.has(i)), days, volume, minutes, streak, status, today }
}

/** Best first. Level on the chosen metric? More time trained wins, then name. */
export function rank(standings: Standing[], metric: Metric): Standing[] {
  const value = (s: Standing) => (metric === 'time' ? s.minutes : s[metric])
  return [...standings].sort((a, b) =>
    value(b) - value(a) || b.minutes - a.minutes || a.member.name.localeCompare(b.member.name))
}
