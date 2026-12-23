import { useEffect, useRef, useState, type PointerEvent, type ReactNode } from 'react'
import { Avatar, StreakCount, Dots, plural } from './parts.tsx'
import { compare } from './lib/compare.ts'
import { weekday, type Standing } from './lib/scoring.ts'

const DAY = 86_400_000

function Position({ rows, place }: { rows: Standing[]; place: number }) {
  const mine = rows[place - 1]
  const rival = place === 1 ? rows[1] : rows[place - 2]
  const gap = rival ? Math.abs(rival.days - mine.days) : 0
  const story = !rival ? 'Invite a friend to compete'
    : place === 1 ? (gap ? `${plural(gap, 'day')} ahead of` : 'Just ahead of')
    : gap ? `${plural(gap, 'day')} behind` : 'Just behind'
  return <>
    <p className="rank"><strong>#{place}</strong><span>of {rows.length}</span></p>
    <p className="chase"><span className="muted">{story}</span>{rival && <b>{rival.member.name}</b>}</p>
  </>
}

function Versus({ rows, place, now }: { rows: Standing[]; place: number; now: Date }) {
  const mine = rows[place - 1]
  const rival = rows[place === 1 ? 1 : place - 2]
  const match = compare(mine.member, rival.member, 'week', now)
  const lead = match.mine - match.theirs
  return <>
    <div className="duel"><Avatar s={mine} /><span className="vs" aria-hidden="true">VS</span><Avatar s={rival} /></div>
    <p className="tally"><span className="sr">Rounds won: you </span>{match.mine}<span aria-hidden="true"> – </span><span className="sr">, them </span>{match.theirs}</p>
    <p className="chase"><span className="muted">{lead > 0 ? "You're beating" : lead < 0 ? "You're chasing" : 'Level with'}</span><b>{rival.member.name}</b></p>
  </>
}

function Month({ s }: { s: Standing }) {
  const today = s.monday + s.today
  const date = new Date(today * DAY)
  const first = Date.UTC(date.getUTCFullYear(), date.getUTCMonth(), 1) / DAY
  const next = Date.UTC(date.getUTCFullYear(), date.getUTCMonth() + 1, 1) / DAY
  const days = Array.from({ length: next - first }, (_, i) => first + i)
  const total = days.filter(d => s.trainedDays.has(d)).length
  const name = date.toLocaleDateString('en-US', { month: 'long', timeZone: 'UTC' })
  return <>
    <p className="month-head"><b>{name}</b><span className="muted">{plural(total, 'day')}</span></p>
    <div className="month" aria-hidden="true">
      {days.map((d, i) => <i key={d} style={i ? undefined : { gridColumnStart: weekday(d) + 1 }}
        className={`${s.trainedDays.has(d) ? 'done' : ''}${d === today ? ' today' : ''}${d > today ? ' future' : ''}`} />)}
    </div>
    <div className="month month-days" aria-hidden="true">{[...'MTWTFSS'].map((d, i) => <span key={i}>{d}</span>)}</div>
  </>
}

/** Square widget with several faces. Swipe, scroll, drag, tap or use the arrow keys to roll to the next. */
export function SmallWidget({ rows, place, now }: { rows: Standing[]; place: number; now: Date }) {
  const mine = rows[place - 1]
  const roller = useRef<HTMLDivElement>(null)
  const drag = useRef<{ y: number; top: number; moved: boolean } | null>(null)
  const [face, setFace] = useState(0)
  // Dots show until the first roll, then only while rolling.
  const [dots, setDots] = useState(true)
  const hide = useRef(0)
  useEffect(() => () => clearTimeout(hide.current), [])

  const faces: ReactNode[] = [
    <><StreakCount s={mine} /><Dots s={mine} /><p className="foot">{mine.days} of {mine.member.goal} days</p></>,
    <Position rows={rows} place={place} />,
    ...(rows.length > 1 ? [<Versus rows={rows} place={place} now={now} />] : []),
    <Month s={mine} />,
  ]

  const rollTo = (index: number) => {
    const el = roller.current!
    const still = matchMedia('(prefers-reduced-motion: reduce)').matches
    el.scrollTo({ top: index * el.clientHeight, behavior: still ? 'auto' : 'smooth' })
  }
  const onScroll = () => {
    const el = roller.current!
    setFace(Math.round(el.scrollTop / el.clientHeight))
    setDots(true)
    clearTimeout(hide.current)
    hide.current = window.setTimeout(() => { setDots(false); if (!drag.current) el.style.scrollSnapType = '' }, 900)
  }

  // Touch scrolls natively. A mouse needs help to drag.
  const onPointerDown = (e: PointerEvent) => {
    if (e.pointerType !== 'mouse' || e.button) return
    drag.current = { y: e.clientY, top: roller.current!.scrollTop, moved: false }
  }
  const onPointerMove = (e: PointerEvent) => {
    const d = drag.current
    const el = roller.current!
    if (!d || (!d.moved && Math.abs(e.clientY - d.y) < 4)) return
    if (!d.moved) { d.moved = true; el.setPointerCapture(e.pointerId); el.style.scrollSnapType = 'none' }
    el.scrollTop = d.top + d.y - e.clientY
  }
  const onPointerUp = (e: PointerEvent) => {
    const d = drag.current
    if (!d) return
    drag.current = null
    if (!d.moved) return
    const el = roller.current!
    const by = d.y - e.clientY
    const from = Math.round(d.top / el.clientHeight)
    rollTo(Math.max(0, Math.min(faces.length - 1, from + (Math.abs(by) > 24 ? Math.sign(by) : 0))))
    // The click that follows a drag isn't a tap.
    el.addEventListener('click', c => c.stopPropagation(), { capture: true, once: true })
  }

  return <section className="widget small" aria-label="Your streak, position, match and month">
    <div ref={roller} className="faces" tabIndex={0} role="group" aria-label="Scroll for more"
      onScroll={onScroll} onClick={() => rollTo((face + 1) % faces.length)}
      onPointerDown={onPointerDown} onPointerMove={onPointerMove} onPointerUp={onPointerUp} onPointerCancel={onPointerUp}>
      {faces.map((content, i) => <div key={i} className="face">{content}</div>)}
    </div>
    <div className={dots ? 'pager show' : 'pager'} aria-hidden="true">{faces.map((_, i) => <i key={i} className={i === face ? 'on' : ''} />)}</div>
  </section>
}
