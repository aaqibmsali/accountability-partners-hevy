import { useLayoutEffect, useRef } from 'react'
import { Avatar, Calendar, Count, Dots, myPart, outOf, status } from './parts.tsx'
import { SmallWidget } from './SmallWidget.tsx'
import { CameraIcon } from './Print.tsx'
import { freshPhoto } from './lib/photos.ts'
import { byUrgency, type Streak, type Week } from './lib/streaks.ts'

export type Size = 'small' | 'medium' | 'large'

/** Slides rows to their new place when the order changes. */
function useReorder(order: string) {
  const list = useRef<HTMLUListElement>(null)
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

function Streaks({ streaks, now, compact = false, onOpen }: { streaks: Streak[]; now: Date; compact?: boolean; onOpen?: (id: string) => void }) {
  const list = useReorder(streaks.map(s => s.them.member.id).join())
  return <ul ref={list} className={compact ? 'friends friends-compact' : 'friends'}>
    {streaks.map(s => {
      const { id, name } = s.them.member
      const photo = freshPhoto(s.them.member, now)
      const row = <>
        <Avatar of={s.them.member} ring={!!photo} />
        <span className="who"><span className="name">{name}</span>{!compact && <span className="sub">{status(s)}</span>}{photo && <span className="sr">New photo</span>}</span>
        <Count streak={s} />
      </>
      return <li key={id} data-id={id} className={s.state}>
        {onOpen ? <button type="button" className="row" onClick={() => onOpen(id)}>{row}</button> : <div className="row">{row}</div>}
      </li>
    })}
  </ul>
}

type Props = { size: Size; me: Week; streaks: Streak[]; now: Date; onSnap?: () => void; onInvite?: () => void; onOpen?: (id: string) => void }

export function Widget({ size, me, streaks, now, onSnap, onInvite, onOpen }: Props) {
  const sorted = [...streaks].sort(byUrgency)
  if (size === 'small') return <SmallWidget me={me} streaks={sorted} now={now} />

  const progress = <p className="progress"><strong>{me.days}</strong> {outOf(me)}</p>
  if (size === 'medium') return <section className="widget medium" aria-label="Your week and your streaks">
    <div className="mine">{progress}<Dots of={me} /><p className="muted">{myPart(me, streaks)}</p></div>
    <Streaks streaks={sorted.slice(0, 3)} now={now} compact />
  </section>

  return <section className="widget large" aria-labelledby="widget-title">
    <header>
      <h2 id="widget-title">Partners</h2>
      {onInvite && streaks.length > 0 && <button type="button" className="link" onClick={onInvite}><span aria-hidden="true">+</span> Invite a friend</button>}
    </header>
    <div className="mine">
      <div className="mine-top">{progress}<p className="muted">{myPart(me, streaks)}</p></div>
      <Calendar of={me} />
      {onSnap && me.trained[me.today] && (freshPhoto(me.member, now)
        ? <p className="shared"><img src={me.member.photo!.src} alt="" width={480} height={480} />Your photo is with your partners for 24 hours</p>
        : <button type="button" className="secondary snap-button" onClick={onSnap}><CameraIcon />Add today's photo</button>)}
    </div>
    {streaks.length > 0 && <h3>Your streaks</h3>}
    {streaks.length ? <Streaks streaks={sorted} now={now} onOpen={onOpen} /> : <div className="none-yet">
      <div className="faces-pair"><Avatar of={me.member} /><span className="avatar open-spot" aria-hidden="true">?</span></div>
      <b>Who keeps you going?</b>
      <p className="muted">Pick a friend to keep your first streak with.</p>
      {onInvite && <button type="button" className="primary" onClick={onInvite}>Invite a friend</button>}
    </div>}
  </section>
}
