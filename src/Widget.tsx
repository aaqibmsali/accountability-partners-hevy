import { useLayoutEffect, useRef, useState } from 'react'
import { Avatar, StreakCount, Dots, duration, kilos, plural } from './parts.tsx'
import { SmallWidget } from './SmallWidget.tsx'
import { rank, type Metric, type Standing } from './lib/scoring.ts'

export type Size = 'small' | 'medium' | 'large'

const DAYS = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun']
const METRICS: [Metric, string][] = [['days', 'Days'], ['volume', 'Volume'], ['time', 'Time']]

function score(s: Standing, metric: Metric) {
  if (metric === 'volume') return kilos(s.volume)
  if (metric === 'time') return duration(s.minutes)
  return `${s.days} of ${s.member.goal}`
}

function outlook(s: Standing) {
  const needed = s.member.goal - s.days
  switch (s.status) {
    case 'hit': return 'Goal hit this week'
    case 'on-track': return `${plural(needed, 'more day')} to go`
    case 'at-risk': return needed === 1 ? 'Train today to hit your goal' : 'Train every day left to hit your goal'
    case 'missed': return 'Goal out of reach this week'
  }
}

/** The week as in Hevy's calendar: dates, with trained days filled in. */
function Calendar({ s }: { s: Standing }) {
  return <div className="calendar" aria-hidden="true">
    {s.trained.map((done, i) => <span key={i} className={`date${done ? ' done' : ''}${i === s.today ? ' today' : ''}`}>
      <small>{DAYS[i]}</small><b>{new Date((s.monday + i) * 86_400_000).getUTCDate()}</b>
    </span>)}
  </div>
}

/** Hevy's completed-set tick, for a completed week. */
function Tick({ s }: { s: Standing }) {
  const hit = s.status === 'hit'
  return <span className={hit ? 'tick hit' : 'tick'}>
    <svg viewBox="0 0 24 24" aria-hidden="true"><path d="m5 12.5 4.5 4.5L19 7.5" /></svg>
    <span className="sr">{hit ? 'Goal hit' : 'Goal not hit yet'}</span>
  </span>
}

/** Slides rows to their new place when the order changes. */
function useReorder(order: string) {
  const list = useRef<HTMLOListElement>(null)
  const tops = useRef(new Map<string, number>())
  useLayoutEffect(() => {
    const still = matchMedia('(prefers-reduced-motion: reduce)').matches
    for (const row of list.current?.querySelectorAll<HTMLElement>('[data-id]') ?? []) {
      const id = row.dataset.id!
      const before = tops.current.get(id)
      const top = row.offsetTop
      if (!still && before !== undefined && before !== top)
        row.animate([{ transform: `translateY(${before - top}px)` }, { transform: 'none' }], { duration: 420, easing: 'cubic-bezier(.2,.8,.2,1)' })
      tops.current.set(id, top)
    }
  }, [order])
  return list
}

function Leaderboard({ rows, metric, you, compact = false, onCompare }: { rows: Standing[]; metric: Metric; you: string; compact?: boolean; onCompare?: (id: string) => void }) {
  const list = useReorder(rows.map(s => s.member.id).join())
  // Compact shows three places: the top three, or the leader and the two around you.
  const mine = rows.findIndex(s => s.member.id === you)
  const places = rows.map((s, i) => ({ s, place: i + 1 }))
  const shown = !compact ? places : mine < 3 ? places.slice(0, 3) : [places[0], ...places.slice(mine - 1, mine + 1)]
  return <ol ref={list} className={compact ? 'board board-compact' : 'board'}>
    {shown.map(({ s, place }) => {
      const isYou = s.member.id === you
      const row = <>
        <span className="place">{place}</span>
        <Avatar s={s} />
        <span className="who">
          <span className="name">{isYou ? 'You' : s.member.name}</span>
          {!compact && <span className={`sub${s.status === 'at-risk' ? ' risk' : ''}`}>
            {s.status === 'at-risk' ? 'Streak at risk' : s.streak ? `${s.streak} week streak` : 'No streak yet'}
          </span>}
        </span>
        <span className="score">{score(s, metric)}</span>
        {!compact && <Tick s={s} />}
      </>
      return <li key={s.member.id} data-id={s.member.id} value={place} className={`${isYou ? 'you' : ''}${s.status === 'hit' ? ' complete' : ''}`}>
        {onCompare && !isYou ? <button type="button" className="row" onClick={() => onCompare(s.member.id)}>{row}<span className="sr">, compare</span></button> : <div className="row">{row}</div>}
      </li>
    })}
  </ol>
}

export function Widget({ size, standings, you, now, onInvite, onCompare }: {
  size: Size; standings: Standing[]; you: string; now: Date; onInvite?: () => void; onCompare?: (id: string) => void
}) {
  const [metric, setMetric] = useState<Metric>('days')
  const rows = rank(standings, size === 'large' ? metric : 'days')
  const mine = rows.find(s => s.member.id === you)
  if (!mine) return null
  const place = rows.indexOf(mine) + 1

  if (size === 'small') return <SmallWidget rows={rows} place={place} now={now} />

  if (size === 'medium') return <section className="widget medium" aria-label="Your streak and the leaderboard">
    <div className="mine">
      <StreakCount s={mine} />
      <Dots s={mine} />
      <p className="muted">{outlook(mine)}</p>
    </div>
    <Leaderboard rows={rows} metric="days" you={you} compact />
  </section>

  const daysLeft = 6 - mine.today
  return <section className="widget large" aria-labelledby="widget-title">
    <header>
      <h2 id="widget-title">Partners</h2>
      {onInvite && <button type="button" className="link" onClick={onInvite}><span aria-hidden="true">+</span> Invite a friend</button>}
    </header>
    <div className="mine">
      <div className="mine-top"><StreakCount s={mine} /><p className="muted">{outlook(mine)}</p></div>
      <Calendar s={mine} />
      <p className="sr">You trained {plural(mine.days, 'day')} this week. Your goal is {mine.member.goal}.</p>
    </div>
    <h3>This week <span className="muted">{daysLeft ? `${plural(daysLeft, 'day')} left` : 'Last day'}</span></h3>
    <div className="pills" role="group" aria-label="Rank by">
      {METRICS.map(([key, label]) => <button key={key} type="button" aria-pressed={metric === key} onClick={() => setMetric(key)}><span>{label}</span></button>)}
    </div>
    <Leaderboard rows={rows} metric={metric} you={you} onCompare={onCompare} />
    {onCompare && rows.length > 1 && <p className="hint">Tap a friend to go head to head</p>}
  </section>
}
