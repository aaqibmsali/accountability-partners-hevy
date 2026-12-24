import type { Member, Streak, Week } from './lib/streaks.ts'

// Pieces shared by the widget sizes.

export const plural = (n: number, word: string) => `${n} ${word}${n === 1 ? '' : 's'}`

/** What follows the number of days trained: "of 4 days", or just "days" past the goal. */
export const outOf = ({ days, member: { goal } }: Week) => days > goal ? 'days' : `of ${plural(goal, 'day')}`

/** `ring` marks someone with a photo to see. */
export function Avatar({ of, ring = false }: { of: Member; ring?: boolean }) {
  return <span className={ring ? 'avatar ring' : 'avatar'} aria-hidden="true">
    {of.avatar ? <img src={of.avatar} alt="" width={96} height={96} /> : of.name[0]?.toUpperCase()}
  </span>
}

export function Flame() {
  return <svg className="flame" viewBox="0 0 24 24" aria-hidden="true"><path d="M12 2c1 4 6 6.5 6 12a6 6 0 0 1-12 0c0-2.2 1-3.8 2.2-5 .3 1.6 1 2.6 2 3C10 8.5 10.5 5 12 2Z" /></svg>
}

function Hourglass() {
  return <svg className="hourglass" viewBox="0 0 24 24" aria-hidden="true"><path d="M6 3h12M6 21h12M8 3v4l4 5 4-5V3M8 21v-4l4-5 4 5v4" /></svg>
}

/** The flame and number, with an hourglass when the streak is about to end. */
export function Count({ streak: { weeks, state } }: { streak: Streak }) {
  if (state === 'paused') return <span className="count none">Paused</span>
  if (state === 'ended') return <span className="count none">Ended</span>
  if (!weeks) return <span className="count none">New</span>
  return <span className="count">
    {state === 'expiring' && <Hourglass />}<Flame /><strong>{weeks}</strong>
    <span className="sr">{plural(weeks, 'week')} together{state === 'expiring' ? ', about to end' : ''}</span>
  </span>
}

/** Who still has to do what. */
export function status({ me, them, state }: Streak): string {
  switch (state) {
    case 'kept': return 'Both done this week'
    case 'your-turn': return "They're done. Your turn"
    case 'their-turn': return `Needs ${plural(them.needed, 'more day')}`
    case 'open': return me.needed === them.needed ? `You both need ${plural(me.needed, 'more day')}` : `You need ${plural(me.needed, 'day')}, they need ${them.needed}`
    case 'expiring': return me.status === 'at-risk' ? 'You have no rest days left' : 'No rest days left'
    case 'paused': return 'Needs to reconnect Hevy'
    case 'ended': return 'Start again on Monday'
  }
}

/** What your own week means for everyone you're partnered with. */
export function myPart(me: Week, streaks: Streak[]): string {
  if (me.status === 'hit') return "You've done your part"
  if (me.status === 'missed') return 'Start again on Monday'
  const alive = streaks.filter(s => s.weeks > 0).length
  return `${plural(me.needed, 'more day')}${alive ? ` to keep ${plural(alive, 'streak')}` : ' to go'}`
}

export function Dots({ of }: { of: Week }) {
  return <span className="dots" aria-hidden="true">
    {of.trained.map((done, i) => <span key={i} className={`dot${done ? ' done' : ''}${i === of.today ? ' today' : ''}`} />)}
  </span>
}

const DAYS = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun']

/** The week as in Hevy's calendar: dates, with trained days filled in. */
export function Calendar({ of }: { of: Week }) {
  return <div className="calendar" aria-hidden="true">
    {of.trained.map((done, i) => <span key={i} className={`date${done ? ' done' : ''}${i === of.today ? ' today' : ''}`}>
      <small>{DAYS[i]}</small><b>{new Date((of.monday + i) * 86_400_000).getUTCDate()}</b>
    </span>)}
  </div>
}
