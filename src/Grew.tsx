import { useEffect, useRef } from 'react'
import { Avatar, Flame, plural } from './parts.tsx'
import type { Streak } from './lib/streaks.ts'

/** The moment a streak grows: last week's number rolls up to this week's. Opens when mounted. */
export function Grew({ streaks, onClose }: { streaks: Streak[]; onClose: () => void }) {
  const dialog = useRef<HTMLDialogElement>(null)
  useEffect(() => { dialog.current?.showModal() }, [])
  const one = streaks.length === 1
  const roll = (weeks: number) => <span className="roll">
    <Flame /><span className="wheel" aria-hidden="true"><span><i>{weeks - 1}</i><i>{weeks}</i></span></span><span className="sr">{plural(weeks, 'week')} together</span>
  </span>
  return <dialog ref={dialog} className="grew" aria-labelledby="grew-title" onClose={onClose}>
    {one
      ? <><div className="faces-pair"><Avatar of={streaks[0].me.member} /><Avatar of={streaks[0].them.member} /></div>
        {roll(streaks[0].weeks)}
        <h2 id="grew-title">{streaks[0].weeks === 1 ? `Your streak with ${streaks[0].them.member.name} has started` : `${streaks[0].weeks} weeks with ${streaks[0].them.member.name}`}</h2></>
      : <><h2 id="grew-title">{streaks.length} streaks grew</h2>
        <ul>{streaks.map(s => <li key={s.them.member.id}><Avatar of={s.them.member} /><span className="name">{s.them.member.name}</span>{roll(s.weeks)}</li>)}</ul></>}
    <p className="muted">You both showed up this week.</p>
    <button type="button" className="primary" onClick={() => dialog.current?.close()}>Keep it going</button>
  </dialog>
}
