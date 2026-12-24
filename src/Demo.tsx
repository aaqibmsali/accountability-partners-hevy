import { useMemo, useRef, useState } from 'react'
import { Grew } from './Grew.tsx'
import { Phone } from './Phone.tsx'
import { Snap } from './Snap.tsx'
import { Together } from './Together.tsx'
import { Widget, type Size } from './Widget.tsx'
import { dayNumber, getStreak, getWeek, type Streak } from './lib/streaks.ts'
import { demoFriends, demoNewFriend, demoNow, demoYou, samplePhoto } from './lib/demo.ts'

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

export default function Demo() {
  const [you, setYou] = useState(() => demoYou(now))
  const [friends, setFriends] = useState(() => demoFriends(now))
  const [notice, setNotice] = useState('')
  const [open, setOpen] = useState<string>()
  const [grew, setGrew] = useState<Streak[]>([])
  const [snapping, setSnapping] = useState(false)
  const invite = useRef<HTMLDialogElement>(null)
  const me = useMemo(() => getWeek(you, now), [you])
  const streaks = useMemo(() => friends.map(f => getStreak(me, f, now)), [me, friends])

  if (embedded) return <main className="embed"><Widget size={embedded} me={me} streaks={streaks} now={now} /></main>

  const friend = demoNewFriend(now)
  const joined = friends.some(f => f.id === friend.id)
  const logged = me.trained[me.today]
  const opened = streaks.find(s => s.them.member.id === open)

  const logWorkout = () => {
    const next = { ...you, days: [...you.days, dayNumber(now, you.timeZone)] }
    const week = getWeek(next, now)
    const kept = friends.map(f => getStreak(week, f, now)).filter(s => s.state === 'kept')
    setYou(next)
    setSnapping(true)
    setGrew(kept)
    setNotice(['Workout logged.', ...kept.map(s => `You and ${s.them.member.name} are now at ${s.weeks} weeks.`)].join(' '))
  }
  const share = (src: string) => {
    setYou(y => ({ ...y, photo: { src, at: now.toISOString() } }))
    setNotice('Photo added. Tap a friend to see it next to theirs.')
  }
  const addFriend = () => {
    setFriends(f => [...f, friend])
    setNotice(`${friend.name} joined. Your streak starts this week.`)
    invite.current?.close()
  }
  const reset = () => { setYou(demoYou(now)); setFriends(demoFriends(now)); setNotice('Sample data reset.') }

  return <main className="page">
    <header className="top">
      <h1>Accountability Partners</h1>
      <p className="muted">A workout streak you keep with a friend. You both hit your weekly goal, it grows. One of you doesn't, it ends.</p>
    </header>

    <section className="screen" aria-label="The widget on a sample Hevy profile, as a concept">
      <div className="profile" aria-hidden="true">
        <p className="handle">{you.name}</p>
        <div className="person">
          <img src={you.avatar} alt="" width={96} height={96} />
          <dl><div><dt>Workouts</dt><dd>{logged ? 88 : 87}</dd></div><div><dt>Followers</dt><dd>34</dd></div><div><dt>Following</dt><dd>21</dd></div></dl>
        </div>
        <p className="dash-title">Dashboard</p>
      </div>
      <Widget size="large" me={me} streaks={streaks} now={now} onSnap={() => setSnapping(true)} onInvite={() => invite.current?.showModal()} onOpen={setOpen} />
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
        medium={<Widget size="medium" me={me} streaks={streaks} now={now} />}
        small={<Widget size="small" me={me} streaks={streaks} now={now} />} />)}</div>
    </section>

    {opened && <Together key={open} streak={opened} now={now} onClose={() => setOpen(undefined)} onNudge={async () => "Nudges aren't sent in this preview."} />}

    {snapping && <Snap workout="Upper B" sample={samplePhoto} onShare={share} onClose={() => setSnapping(false)} />}

    {!snapping && grew.length > 0 && <Grew streaks={grew} onClose={() => setGrew([])} />}

    <dialog ref={invite} aria-labelledby="invite-title">
      <h2 id="invite-title">Invite a friend</h2>
      <p className="muted">Friends will join from a link and connect their own Hevy account. Links aren't live in this preview, so you can add a sample friend instead.</p>
      <button type="button" className="primary" disabled={joined} onClick={addFriend}>{joined ? `${friend.name} has joined` : `Add ${friend.name}`}</button>
      <button type="button" className="secondary" onClick={() => invite.current?.close()}>Close</button>
    </dialog>
  </main>
}
