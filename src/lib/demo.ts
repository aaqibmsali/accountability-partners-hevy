import { dayNumber, type Friend, type Workout } from './streaks.ts'

// Sample group in the shape Hevy's API returns, so it runs through the real streak logic.

const timeZone = 'UTC'
const DAY = 86_400_000

/** The preview is always set on Thursday evening of the current week, so there is something at stake. */
export function demoNow(real = new Date()): Date {
  const day = dayNumber(real, timeZone)
  return new Date((day - ((day + 3) % 7) + 3) * DAY + 19 * 3_600_000)
}

export const makeWorkout = (start: number, title: string): Workout =>
  ({ id: `demo-${start}`, title, start_time: new Date(start).toISOString() })

/** `week` is the days trained so far this week, 0 = Monday. */
type Seed = { photo?: string; name: string; goal: number; pastWeeks: number; week: number[]; isNew?: boolean }

function build({ name, goal, pastWeeks, week, isNew, photo }: Seed, now: Date): Friend {
  const monday = demoNow(now).getTime() - 3 * DAY - 19 * 3_600_000
  const at = (day: number, hour: number) => makeWorkout(monday + day * DAY + hour * 3_600_000, 'Session')
  const workouts = week.map(d => at(d, 7))
  const pattern = [0, 1, 3, 4, 5]
  for (let w = 1; w <= pastWeeks; w++) for (const d of pattern.slice(0, goal)) workouts.push(at(d - w * 7, 18))
  const since = new Date(isNew ? monday : monday - 365 * DAY).toISOString()
  return { id: name, name, avatar: `/avatars/${name.split('.')[0]}.webp`, goal, timeZone, since, workouts,
    photo: photo ? { src: photo, at: new Date(monday + 3 * DAY + 8 * 3_600_000).toISOString() } : undefined }
}

/** Stands in for the camera. */
export const samplePhoto = '/photos/dumbbells.webp'

export const demoYou = (now: Date) => build({ name: 'mateo.moves', goal: 4, pastWeeks: 20, week: [0, 1, 2] }, now)

export const demoFriends = (now: Date) => [
  { name: 'maya.sets', goal: 4, pastWeeks: 12, week: [0, 1, 2, 3], photo: '/photos/barbell.webp' },
  { name: 'nora.lifts', goal: 3, pastWeeks: 8, week: [1, 3], photo: '/photos/kettlebell.webp' },
  { name: 'leo.reps', goal: 5, pastWeeks: 6, week: [1] },
  { name: 'arjun.trains', goal: 5, pastWeeks: 3, week: [0, 1, 2, 3] },
].map(seed => build(seed, now))

export const demoNewFriend = (now: Date) => build({ name: 'zoe.in.motion', goal: 3, pastWeeks: 4, week: [0, 2], isNew: true }, now)
