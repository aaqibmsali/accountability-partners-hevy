import { useEffect, useRef, useState, type PointerEvent, type ReactNode } from 'react'
import { Avatar, Count, Dots, myPart, plural, status } from './parts.tsx'
import { freshPhoto, photoAge } from './lib/photos.ts'
import { weekday, type Streak, type Week } from './lib/streaks.ts'

const DAY = 86_400_000

/** The streak that needs attention most. */
function Closest({ streak }: { streak: Streak }) {
  return <>
    <div className="faces-pair"><Avatar of={streak.me.member} /><Avatar of={streak.them.member} /></div>
    <Count streak={streak} />
    <p className="with"><b>{streak.them.member.name}</b><span className="muted">{status(streak)}</span></p>
  </>
}

/** A partner's latest photo, filling the widget. */
function LatestPhoto({ streak, now }: { streak: Streak; now: Date }) {
  const { member } = streak.them
  return <div className="photo-face">
    <img src={member.photo!.src} alt={`${member.name}'s workout photo`} width={480} height={480} draggable={false} />
    <div className="over">
      <Count streak={streak} />
      <p className="with"><b>{member.name}</b><span>{photoAge(member.photo!, now)}</span></p>
    </div>
  </div>
}

function Month({ of }: { of: Week }) {
  const today = of.monday + of.today
  const date = new Date(today * DAY)
  const first = Date.UTC(date.getUTCFullYear(), date.getUTCMonth(), 1) / DAY
  const next = Date.UTC(date.getUTCFullYear(), date.getUTCMonth() + 1, 1) / DAY
  const days = Array.from({ length: next - first }, (_, i) => first + i)
  const total = days.filter(d => of.trainedDays.has(d)).length
  const name = date.toLocaleDateString('en-US', { month: 'long', timeZone: 'UTC' })
  return <>
    <p className="month-head"><b>{name}</b><span className="muted">{plural(total, 'day')}</span></p>
    <div className="month" aria-hidden="true">
      {days.map((d, i) => <i key={d} style={i ? undefined : { gridColumnStart: weekday(d) + 1 }}
        className={`${of.trainedDays.has(d) ? 'done' : ''}${d === today ? ' today' : ''}${d > today ? ' future' : ''}`} />)}
    </div>
    <div className="month month-days" aria-hidden="true">{[...'MTWTFSS'].map((d, i) => <span key={i}>{d}</span>)}</div>
  </>
}

/** Square widget with several faces. Swipe, scroll, drag, tap or use the arrow keys to roll to the next. */
export function SmallWidget({ me, streaks, now }: { me: Week; streaks: Streak[]; now: Date }) {
  const roller = useRef<HTMLDivElement>(null)
  const drag = useRef<{ y: number; top: number; moved: boolean } | null>(null)
  const [face, setFace] = useState(0)
  // Dots show until the first roll, then only while rolling.
  const [dots, setDots] = useState(true)
  const hide = useRef(0)
  useEffect(() => () => clearTimeout(hide.current), [])

  const latest = streaks.filter(s => freshPhoto(s.them.member, now))
    .sort((a, b) => b.them.member.photo!.at.localeCompare(a.them.member.photo!.at))[0]
  const faces: ReactNode[] = [
    ...(streaks.length ? [<Closest streak={streaks[0]} />] : []),
    ...(latest ? [<LatestPhoto streak={latest} now={now} />] : []),
    <><p className="progress"><strong>{me.days}</strong> of {me.member.goal} days</p><Dots of={me} /><p className="muted">{myPart(me, streaks)}</p></>,
    ...(streaks.length > 1 ? [<ul className="mini">{streaks.slice(0, 4).map(s => <li key={s.them.member.id}><Avatar of={s.them.member} /><Count streak={s} /></li>)}</ul>] : []),
    <Month of={me} />,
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

  return <section className="widget small" aria-label="Your streaks and your week">
    <div ref={roller} className="faces" tabIndex={0} role="group" aria-label="Scroll for more"
      onScroll={onScroll} onClick={() => rollTo((face + 1) % faces.length)}
      onPointerDown={onPointerDown} onPointerMove={onPointerMove} onPointerUp={onPointerUp} onPointerCancel={onPointerUp}>
      {faces.map((content, i) => <div key={i} className="face">{content}</div>)}
    </div>
    <div className={dots ? 'pager show' : 'pager'} aria-hidden="true">{faces.map((_, i) => <i key={i} className={i === face ? 'on' : ''} />)}</div>
  </section>
}
