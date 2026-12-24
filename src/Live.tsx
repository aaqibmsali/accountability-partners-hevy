import { useCallback, useEffect, useMemo, useRef, useState, type ReactNode } from 'react'
import { Grew } from './Grew.tsx'
import { Together } from './Together.tsx'
import { Widget } from './Widget.tsx'
import { Avatar } from './parts.tsx'
import { demoFriends, demoNow, demoYou } from './lib/demo.ts'
import { takeGrown } from './lib/seen.ts'
import { getStreak, getWeek, type Friend, type Member, type Streak } from './lib/streaks.ts'

type State = { configured: boolean; me: Member | null; friends: Friend[]; isSetUp?: boolean; sharePhotos?: boolean; disconnected?: boolean }
type Invite = { name: string; avatar: string | null; own: boolean }

async function call<T>(path: string, body?: object): Promise<T> {
  const response = await fetch(path, body && { method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify(body) })
  const data = await response.json().catch(() => ({}))
  if (!response.ok) throw new Error(data.error ?? 'Something went wrong. Try again.')
  return data
}

const timeZone = Intl.DateTimeFormat().resolvedOptions().timeZone
const joinCode = /^\/join\/([0-9a-f]{48})$/.exec(location.pathname)?.[1]
const loginLink = `/auth/hevy?${new URLSearchParams({ tz: timeZone, ...(joinCode && { join: joinCode }) })}`
const LOGIN_PROBLEMS: Record<string, string> = {
  declined: "You didn't connect Hevy, so nothing was shared.",
  expired: 'That login took too long. Try again.',
  failed: "Hevy couldn't log you in. Try again in a minute.",
}
const loginProblem = LOGIN_PROBLEMS[new URLSearchParams(location.search).get('login') ?? '']

/** Runs an action, keeping its error and busy state for the screen. */
function useAction() {
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState('')
  const run = async (action: () => Promise<unknown>) => {
    setBusy(true)
    setError('')
    try { await action() } catch (e) { setError(e instanceof Error ? e.message : 'Something went wrong. Try again.') }
    setBusy(false)
  }
  return { busy, error, run }
}

const Shares = () => <ul className="shares">
  <li><b>Partners you accept see</b> your username, picture, weekly goal and the days you train.</li>
  <li><b>They never see</b> your exercises, weights or notes.</li>
  <li><b>You can stop</b> at any time and delete everything.</li>
</ul>

const Footer = ({ children }: { children?: ReactNode }) => <footer className="foot">
  <p>{children}<a href="/demo">See the demo</a><a href="/privacy">Privacy</a></p>
  <p className="muted">An independent companion to Hevy, not made or endorsed by Hevy.</p>
</footer>

const sampleNow = demoNow()
const sampleMe = getWeek(demoYou(sampleNow), sampleNow)
const sampleStreaks = demoFriends(sampleNow).slice(0, 3).map(f => getStreak(sampleMe, f, sampleNow))

function Welcome({ configured, invite, problem }: { configured: boolean; invite?: Invite; problem?: string }) {
  return <main className="page">
    <header className="top">
      {invite && <Avatar of={{ name: invite.name, avatar: invite.avatar ?? undefined } as Member} />}
      <h1>{invite ? `${invite.name} wants to keep a streak with you` : 'Accountability Partners'}</h1>
      <p className="muted">A workout streak you keep with a friend. You both hit your weekly goal, it grows. One of you doesn't, it ends.</p>
    </header>
    {(problem || loginProblem) && <p className="error" role="alert">{problem || loginProblem}</p>}
    {!invite && <div className="sample" aria-hidden="true" inert><Widget size="large" me={sampleMe} streaks={sampleStreaks} now={sampleNow} /></div>}
    {invite && <Shares />}
    {configured ? <a className="primary button" href={loginLink}>Log in with Hevy</a> : <p className="error">Hevy login isn't set up yet. You can still try the demo.</p>}
    {!invite && <Shares />}
    <Footer />
  </main>
}

function Goal({ value, onChange }: { value: number; onChange: (n: number) => void }) {
  return <fieldset className="goal">
    <legend>Days you'll train each week</legend>
    <div>{[1, 2, 3, 4, 5, 6, 7].map(n => <label key={n}><input type="radio" name="goal" checked={n === value} onChange={() => onChange(n)} /><span>{n}</span></label>)}</div>
  </fieldset>
}

function Photos({ on, onChange }: { on: boolean; onChange: (on: boolean) => void }) {
  return <label className="check"><input type="checkbox" checked={on} onChange={e => onChange(e.target.checked)} />
    <span><b>Share workout photos</b><span className="muted">When you add a photo to a workout in Hevy, partners can see it here for 24 hours.</span></span></label>
}

function Setup({ onDone }: { onDone: () => Promise<void> }) {
  const [goal, setGoal] = useState(3)
  const [photos, setPhotos] = useState(false)
  const { busy, error, run } = useAction()
  return <main className="page">
    <header className="top"><h1>Set your weekly goal</h1><p className="muted">Pick what you can keep up every week. Your partners have their own goals.</p></header>
    <Goal value={goal} onChange={setGoal} />
    <Photos on={photos} onChange={setPhotos} />
    <p className="error" role="alert">{error}</p>
    <button type="button" className="primary" disabled={busy} onClick={() => run(async () => { await call('/api/settings', { goal, timeZone, sharePhotos: photos }); await onDone() })}>Continue</button>
  </main>
}

function Accept({ invite, onDone }: { invite: Invite; onDone: () => Promise<void> }) {
  const { busy, error, run } = useAction()
  return <main className="page">
    <header className="top">
      <Avatar of={{ name: invite.name, avatar: invite.avatar ?? undefined } as Member} />
      <h1>Keep a streak with {invite.name}?</h1>
      <p className="muted">You'll see each other's username, picture, weekly goal and training days.</p>
    </header>
    <p className="error" role="alert">{invite.own ? 'This is your own invite. Send it to a friend.' : error}</p>
    {!invite.own && <button type="button" className="primary" disabled={busy} onClick={() => run(async () => { await call('/api/join', { code: joinCode }); await onDone() })}>Start our streak</button>}
    <a className="secondary button" href="/">{invite.own ? 'Go to my streaks' : 'Not now'}</a>
  </main>
}

/** A dialog that opens when mounted. */
function Sheet({ title, onClose, children }: { title: string; onClose: () => void; children: ReactNode }) {
  const dialog = useRef<HTMLDialogElement>(null)
  useEffect(() => { dialog.current?.showModal() }, [])
  return <dialog ref={dialog} className="snap" aria-label={title} onClose={onClose}>
    <header><h2>{title}</h2><button type="button" className="link" onClick={() => dialog.current?.close()}>Done</button></header>
    {children}
  </dialog>
}

/** Opens the phone's share menu, or copies the text where there isn't one. */
async function share(text: string, url: string): Promise<string> {
  if (navigator.share) {
    try { await navigator.share({ text, url }); return '' } catch (e) { if ((e as Error).name === 'AbortError') return '' }
  }
  await navigator.clipboard.writeText(`${text} ${url}`)
  return 'Copied. Paste it in a message.'
}

function InviteSheet({ onClose }: { onClose: () => void }) {
  const [url, setUrl] = useState('')
  const [notice, setNotice] = useState('')
  const { error, run } = useAction()
  const asked = useRef(false)
  useEffect(() => {
    if (asked.current) return
    asked.current = true
    run(async () => setUrl((await call<{ url: string }>('/api/invites', {})).url))
  })
  return <Sheet title="Invite a friend" onClose={onClose}>
    <p className="muted">They'll need a Hevy account. Once they accept, you'll see each other's username, picture, weekly goal and training days.</p>
    <input className="invite-link" readOnly value={url} aria-label="Invite link" onFocus={e => e.target.select()} />
    <p className="error" role="alert">{error}</p>
    <button type="button" className="primary" disabled={!url} onClick={() => run(async () => setNotice(await share('Keep a workout streak with me on Hevy?', url)))}>Send invite</button>
    <p className="muted">Works for one friend, for 7 days.</p>
    <p className="notice" role="status">{notice}</p>
  </Sheet>
}

function Settings({ state, onSaved, onClose }: { state: State; onSaved: () => Promise<void>; onClose: () => void }) {
  const goals = state.me!.goals ?? []
  const [goal, setGoal] = useState(goals.at(-1)?.goal ?? 3)
  const [photos, setPhotos] = useState(!!state.sharePhotos)
  const [notice, setNotice] = useState('')
  const [sure, setSure] = useState(false)
  const { busy, error, run } = useAction()
  const changed = goal !== goals.at(-1)?.goal
  const save = () => run(async () => {
    await call('/api/settings', { ...(changed && { goal }), timeZone, sharePhotos: photos })
    await onSaved()
    setNotice(changed && state.friends.length ? 'Saved. Your new goal starts on Monday.' : 'Saved.')
  })
  return <Sheet title="Settings" onClose={onClose}>
    <Goal value={goal} onChange={setGoal} />
    <Photos on={photos} onChange={setPhotos} />
    <button type="button" className="primary" disabled={busy} onClick={save}>Save</button>
    <p className="notice" role="status">{notice}</p>
    <p className="error" role="alert">{error}</p>
    <button type="button" className="secondary" disabled={busy} onClick={() => run(async () => { await call('/api/logout', {}); location.href = '/' })}>Log out</button>
    <button type="button" className="secondary danger" disabled={busy} onClick={() => sure ? run(async () => { await call('/api/delete', {}); location.href = '/' }) : setSure(true)}>
      {sure ? 'Delete for good, ending every streak' : 'Delete my data'}</button>
  </Sheet>
}

export default function Live() {
  const [state, setState] = useState<State>()
  const [invite, setInvite] = useState<Invite>()
  const [inviteProblem, setInviteProblem] = useState('')
  const [offline, setOffline] = useState(false)
  const [open, setOpen] = useState<string>()
  const [sheet, setSheet] = useState<'invite' | 'settings'>()
  const [grew, setGrew] = useState<Streak[]>([])
  const [now, setNow] = useState(() => new Date())

  const load = useCallback(async () => {
    try { setState(await call<State>('/api/state')); setNow(new Date()); setOffline(false) } catch { setOffline(true) }
  }, [])
  useEffect(() => {
    load()
    if (joinCode) call<Invite>(`/api/invites/${joinCode}`).then(setInvite, (e: Error) => setInviteProblem(e.message))
    const refresh = () => { if (!document.hidden) load() }
    const timer = setInterval(refresh, 60_000)
    document.addEventListener('visibilitychange', refresh)
    return () => { clearInterval(timer); document.removeEventListener('visibilitychange', refresh) }
  }, [load])

  const me = useMemo(() => state?.me && getWeek(state.me, now), [state, now])
  const streaks = useMemo(() => me ? state!.friends.map(f => getStreak(me, f, now)) : [], [me, state, now])

  useEffect(() => {
    if (!state?.isSetUp || state.disconnected) return
    const grown = takeGrown(streaks)
    if (grown.length) setGrew(grown)
  }, [state, streaks])

  if (!state || (joinCode && !invite && !inviteProblem))
    return <main className="page"><p className={offline ? 'error' : 'muted'} role="status">{offline ? "Can't reach the app. Check your connection." : 'Loading…'}</p></main>
  if (!me || state.disconnected) return <Welcome configured={state.configured} invite={invite} problem={inviteProblem || (state.disconnected ? 'Hevy is disconnected. Log in again to keep your streaks.' : '')} />
  if (!state.isSetUp) return <Setup onDone={load} />
  if (joinCode && invite) return <Accept invite={invite} onDone={async () => { location.href = '/' }} />

  const opened = streaks.find(s => s.them.member.id === open)
  const nudge = (name: string) => share(`Your turn, ${name}! Get your workout in and keep our streak going.`, location.origin)
  return <main className="page">
    <header className="top"><h1>Accountability Partners</h1></header>
    {(inviteProblem || offline) && <p className="error" role="alert">{inviteProblem || "Can't reach the app. This may be out of date."}</p>}
    <Widget size="large" me={me} streaks={streaks} now={now} onInvite={() => setSheet('invite')} onOpen={setOpen} />
    <Footer><button type="button" className="link" onClick={() => setSheet('settings')}>Settings</button></Footer>
    {opened && <Together key={open} streak={opened} now={now} onClose={() => setOpen(undefined)} onNudge={nudge}
      onLeave={async () => { await call('/api/leave', { id: open }); setOpen(undefined); await load() }} />}
    {!opened && !sheet && grew.length > 0 && <Grew streaks={grew} onClose={() => setGrew([])} />}
    {sheet === 'invite' && <InviteSheet onClose={() => { setSheet(undefined); load() }} />}
    {sheet === 'settings' && <Settings state={state} onSaved={load} onClose={() => setSheet(undefined)} />}
  </main>
}
