import { useMemo, useRef, useState } from 'react'
import { Compare } from './Compare.tsx'
import { Phone } from './Phone.tsx'
import { Widget, type Size } from './Widget.tsx'
import { getStanding, type Member } from './lib/scoring.ts'
import { YOU, demoFriend, demoGroup, demoNow, makeWorkout } from './lib/demo.ts'

// Outline icons for the mock profile screen around the widget.
const ICONS = {
  Statistics: 'M4 4v16h16M8 14l3-3 3 2 5-6M15 7h4v4',
  Exercises: 'M3 10v4M6 7v10M18 7v10M21 10v4M6 12h12',
  Measures: 'M12 5a1.5 1.5 0 1 0 0-.01M5 9h14M10 9v12M14 9v12M10 15h4',
  Calendar: 'M4 6h16v14H4zM8 3v5M16 3v5M4 11h16',
  Home: 'M4 11l8-7 8 7M6 10v10h4v-6h4v6h4V10',
  Workout: 'M3 10v4M6 7v10M18 7v10M21 10v4M6 12h12',
  Profile: 'M5 21a7 7 0 0 1 14 0M12 12a4 4 0 1 0 0-8 4 4 0 0 0 0 8Z',
}
const Icon = ({ name }: { name: keyof typeof ICONS }) => <svg className="icon" viewBox="0 0 24 24" aria-hidden="true"><path d={ICONS[name]} /></svg>

const now = demoNow()
const today = now.toLocaleDateString('en-US', { weekday: 'short', month: 'short', day: 'numeric', timeZone: 'UTC' })
const SIZES: Size[] = ['large', 'medium', 'small']

// ?widget=small|medium|large shows that widget alone, for embedding.
const embedded = SIZES.find(s => s === new URLSearchParams(location.search).get('widget'))

export default function App() {
  const [group, setGroup] = useState<Member[]>(() => demoGroup(now))
  const [notice, setNotice] = useState('')
  const [rival, setRival] = useState<string>()
  const invite = useRef<HTMLDialogElement>(null)
  const standings = useMemo(() => group.map(m => getStanding(m, now)), [group])

  if (embedded) return <main className="embed"><Widget size={embedded} standings={standings} you={YOU} now={now} /></main>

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
      <p className="muted">Streaks and a weekly leaderboard for the friends you train with, from your Hevy workouts. Shown here on a sample profile, as a concept.</p>
    </header>

    <section className="screen" aria-label="The widget on a Hevy profile">
      <div className="profile" aria-hidden="true">
        <p className="handle">{YOU}</p>
        <div className="person">
          <img src={standings.find(s => s.member.id === YOU)!.member.avatar} alt="" width={96} height={96} />
          <dl><div><dt>Workouts</dt><dd>{logged ? 88 : 87}</dd></div><div><dt>Followers</dt><dd>34</dd></div><div><dt>Following</dt><dd>21</dd></div></dl>
        </div>
        <p className="dash-title">Dashboard</p>
      </div>
      <Widget size="large" standings={standings} you={YOU} now={now} onInvite={() => invite.current?.showModal()} onCompare={setRival} />
      <div className="tiles" aria-hidden="true">{(['Statistics', 'Exercises', 'Measures', 'Calendar'] as const).map(n => <span key={n}><Icon name={n} />{n}</span>)}</div>
      <div className="tabbar" aria-hidden="true">{(['Home', 'Workout', 'Profile'] as const).map(n => <span key={n} className={n === 'Profile' ? 'on' : ''}><Icon name={n} />{n}</span>)}</div>
    </section>

    <section className="try" aria-labelledby="try-title">
      <h2 id="try-title">Try it with sample data</h2>
      <p className="muted">Finish a workout in Hevy and the widget updates. This button stands in for that.</p>
      <button type="button" className="primary" onClick={logged ? reset : logWorkout}>{logged ? 'Reset sample data' : 'Log a sample workout'}</button>
      <p className="notice" role="status">{notice}</p>
    </section>

    <section className="phones-section" aria-labelledby="sizes-title">
      <h2 id="sizes-title">On your home screen</h2>
      <p className="muted">The medium and small sizes, as a mockup. Phone widgets would need an iPhone and Android app. Swipe up on the square one, or tap it, to roll through its faces.</p>
      <div className="phones">{(['ios', 'android'] as const).map(os => <Phone key={os} os={os} date={today}
        medium={<Widget size="medium" standings={standings} you={YOU} now={now} />}
        small={<Widget size="small" standings={standings} you={YOU} now={now} />} />)}</div>
    </section>

    <Compare key={rival ?? 'none'} me={standings.find(s => s.member.id === YOU)!} them={standings.find(s => s.member.id === rival)} now={now} onClose={() => setRival(undefined)} />

    <dialog ref={invite} aria-labelledby="invite-title">
      <h2 id="invite-title">Invite a friend</h2>
      <p className="muted">Friends will join from a link and connect their own Hevy account. Links aren't live in this preview, so you can add a sample friend instead.</p>
      <button type="button" className="primary" disabled={joined} onClick={addFriend}>{joined ? `${friend.name} has joined` : `Add ${friend.name}`}</button>
      <button type="button" className="secondary" onClick={() => invite.current?.close()}>Close</button>
    </dialog>
  </main>
}
