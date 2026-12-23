import { dayNumber, type Member, type Workout } from './scoring.ts'

// Sample group in the shape Hevy's API returns, so it runs through the real scoring.

const timeZone = 'UTC'
const DAY = 86_400_000

/** The preview is always set on Thursday evening of the current week, so there is a race to look at. */
export function demoNow(real = new Date()): Date {
  const day = dayNumber(real, timeZone)
  return new Date((day - ((day + 3) % 7) + 3) * DAY + 19 * 3_600_000)
}

type Session = [title: string, minutes: number, kg: number]

export function makeWorkout(start: number, [title, minutes, kg]: Session): Workout {
  return {
    id: `demo-${title}-${start}`, title,
    start_time: new Date(start).toISOString(),
    end_time: new Date(start + minutes * 60_000).toISOString(),
    exercises: ['Main lift', 'Second lift', 'Accessory'].map((name, i) => ({
      title: name,
      sets: Array.from({ length: 4 }, () => ({ type: 'normal', weight_kg: kg / (i + 1), reps: 10 })),
    })),
  }
}

type Seed = { name: string; goal: number; pastWeeks: number; week: (Session | null)[] }

function build({ name, goal, pastWeeks, week }: Seed, now: Date): Member {
  const monday = demoNow(now).getTime() - 3 * DAY - 19 * 3_600_000
  const at = (days: number, hour: number) => monday + days * DAY + hour * 3_600_000
  const workouts = week.flatMap((s, i) => (s ? [makeWorkout(at(i, 7 + i), s)] : []))
  for (let w = 1; w <= pastWeeks; w++)
    for (let d = 0; d < goal; d++) workouts.push(makeWorkout(at(d - w * 7, 18), ['Session', 50, 40]))
  return { id: name, name, avatar: `/avatars/${name.split('.')[0]}.webp`, goal, timeZone, workouts }
}

export const YOU = 'mateo.moves'

export const demoGroup = (now: Date): Member[] => [
  { name: 'maya.sets', goal: 4, pastWeeks: 10, week: [['Push', 52, 40], ['Pull', 48, 42], ['Legs', 61, 60], ['Arms', 36, 18]] },
  { name: 'arjun.trains', goal: 5, pastWeeks: 3, week: [['Upper A', 45, 50], ['Lower A', 50, 85], ['Upper B', 42, 48], ['Lower B', 40, 80]] },
  { name: YOU, goal: 4, pastWeeks: 5, week: [['Upper A', 58, 45], ['Arms', 34, 16], ['Lower A', 62, 70], null] },
  { name: 'nora.lifts', goal: 3, pastWeeks: 8, week: [null, ['Full Body', 55, 38], null, ['Full Body', 58, 40]] },
  { name: 'leo.reps', goal: 5, pastWeeks: 1, week: [null, ['Leg day before work', 44, 65], null, null] },
].map(seed => build(seed as Seed, now))

export const demoFriend = (now: Date): Member =>
  build({ name: 'zoe.in.motion', goal: 3, pastWeeks: 2, week: [['Glutes', 47, 55], null, ['Upper', 41, 25], null] }, now)
