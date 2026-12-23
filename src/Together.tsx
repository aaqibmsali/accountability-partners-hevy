import { useEffect, useRef, useState } from 'react'
import { Avatar, Count, Dots, plural, status } from './parts.tsx'
import { Print } from './Print.tsx'
import { freshPhoto, photoAge } from './lib/photos.ts'
import type { Streak, Week } from './lib/streaks.ts'

/** One shared streak up close. Opens when mounted. */
export function Together({ streak, now, onClose }: { streak: Streak; now: Date; onClose: () => void }) {
  const dialog = useRef<HTMLDialogElement>(null)
  const [nudged, setNudged] = useState(false)
  useEffect(() => { dialog.current?.showModal() }, [])

  const { me, them, weeks, state } = streak
  const name = them.member.name
  const prints = [{ member: me.member, label: 'You' }, { member: them.member, label: name }]
    .flatMap(p => { const photo = freshPhoto(p.member, now); return photo ? [{ ...p, photo }] : [] })
  const line = (week: Week, label: string) => <li>
    <Avatar of={week.member} /><span className="who"><b>{label}</b><span className="sub">{week.days} of {week.member.goal} days</span></span><Dots of={week} />
  </li>
  const next = state === 'kept' ? `You both showed up. That's ${plural(weeks, 'week')} together.`
    : state === 'ended' ? 'This one got away. A new streak starts on Monday.'
    : weeks ? `Both hit your goals by Sunday and it becomes ${weeks + 1}.` : 'Both hit your goals by Sunday to start your streak.'

  return <dialog ref={dialog} className="together" aria-labelledby="together-title" onClose={onClose}
    onClick={e => { if (e.target === e.currentTarget) dialog.current?.close() }}>
    <div className="together-body">
      <header><h2 id="together-title">You and {name}</h2><button type="button" className="link" onClick={() => dialog.current?.close()}>Done</button></header>
      <div className={`pair ${state}`}>
        {prints.length
          ? <div className={`prints of-${prints.length}`}>{prints.map(p => <Print key={p.label} photo={p.photo} alt={`Workout photo from ${p.label === 'You' ? 'you' : name}`} caption={p.label} note={photoAge(p.photo, now)} />)}</div>
          : <div className="faces-pair"><Avatar of={me.member} /><Avatar of={them.member} /></div>}
        <Count streak={streak} />
        {weeks > 0 && <p className="muted" aria-hidden="true">{weeks === 1 ? 'week' : 'weeks'} together</p>}
      </div>
      <p className={`next ${state}`}><b>{status(streak)}</b>{next}</p>
      <ul className="lines">{line(me, 'You')}{line(them, name)}</ul>
      {them.needed > 0 && state !== 'ended' && <button type="button" className="primary" disabled={nudged} onClick={() => setNudged(true)}>{nudged ? 'Nudged' : `Nudge ${name}`}</button>}
      <p className="notice" role="status">{nudged && "Nudges aren't sent in this preview."}</p>
    </div>
  </dialog>
}
