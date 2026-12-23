import { useMemo, useRef, useState } from 'react'
import { Widget, type Size } from './Widget.tsx'
import { getStanding, type Member } from './lib/scoring.ts'
import { YOU, demoFriend, demoGroup, demoNow, makeWorkout } from './lib/demo.ts'

const now = demoNow()
const SIZES: Size[] = ['large', 'medium', 'small']

// ?widget=small|medium|large shows that widget alone, for embedding.
const embedded = SIZES.find(s => s === new URLSearchParams(location.search).get('widget'))

export default function App() {
  const [group, setGroup] = useState<Member[]>(() => demoGroup(now))
  const [notice, setNotice] = useState('')
  const invite = useRef<HTMLDialogElement>(null)
  const standings = useMemo(() => group.map(m => getStanding(m, now)), [group])

  if (embedded) return <main className="embed"><Widget size={embedded} standings={standings} you={YOU} /></main>

  const friend = demoFriend(now)
  const joined = group.some(m => m.id === friend.id)
  const logged = group.find(m => m.id === YOU)!.workouts.some(w => w.title === 'Upper B')

  const logWorkout = () => {
    const workout = makeWorkout(now.getTime() - 70 * 60_000, ['Upper B', 64, 50])
    const next = group.map(m => (m.id === YOU ? { ...m, workouts: [...m.workouts, workout] } : m))
    const mine = getStanding(next.find(m => m.id === YOU)!, now)
    setGroup(next)
    setNotice(`${workout.title} logged. ${mine.status === 'hit' ? `Goal hit: ${mine.streak} week streak.` : `${mine.days} of ${mine.member.goal} days done.`}`)
  }
  const addFriend = () => {
    setGroup(g => [...g, friend])
    setNotice(`${friend.name} joined your partners.`)
    invite.current?.close()
  }
  const reset = () => { setGroup(demoGroup(now)); setNotice('Sample data reset.') }

  return <main className="page">
    <header className="top">
      <h1>Accountability Partners</h1>
      <p className="muted">Streaks and a weekly leaderboard for the friends you train with, from your Hevy workouts.</p>
    </header>

    <Widget size="large" standings={standings} you={YOU} onInvite={() => invite.current?.showModal()} />

    <section className="try" aria-labelledby="try-title">
      <h2 id="try-title">Try it with sample data</h2>
      <p className="muted">Finish a workout in Hevy and the widget updates. This button stands in for that.</p>
      <button type="button" className="primary" onClick={logged ? reset : logWorkout}>{logged ? 'Reset sample data' : 'Log a sample workout'}</button>
      <p className="notice" role="status">{notice}</p>
    </section>

    <section aria-labelledby="sizes-title">
      <h2 id="sizes-title">Smaller sizes</h2>
      <div className="sizes">
        <Widget size="medium" standings={standings} you={YOU} />
        <Widget size="small" standings={standings} you={YOU} />
      </div>
    </section>

    <dialog ref={invite} aria-labelledby="invite-title">
      <h2 id="invite-title">Invite a friend</h2>
      <p className="muted">Friends will join from a link and connect their own Hevy account. Links aren't live in this preview, so you can add a sample friend instead.</p>
      <button type="button" className="primary" disabled={joined} onClick={addFriend}>{joined ? `${friend.name} has joined` : `Add ${friend.name}`}</button>
      <button type="button" className="secondary" onClick={() => invite.current?.close()}>Close</button>
    </dialog>
  </main>
}
