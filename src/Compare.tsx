import { useEffect, useRef, useState } from 'react'
import { Avatar, Flame, duration, kilos, plural } from './parts.tsx'
import { compare, type Match, type Period, type Round, type RoundKey } from './lib/compare.ts'
import type { Standing } from './lib/scoring.ts'

const TITLES: Record<RoundKey, string> = { days: 'Days trained', time: 'Workout time', volume: 'Total volume' }
const PERIODS: [Period, string][] = [['week', 'This week'], ['month', 'Last 30 days']]

const show = (key: RoundKey, n: number) => (key === 'days' ? String(n) : key === 'time' ? duration(n) : kilos(n))

/** The closest thing the person can do to win a round they're losing. */
function nextMove({ rounds, mine, theirs }: Match, name: string) {
  const gap = (key: RoundKey) => { const r = rounds.find(x => x.key === key)!; return r.theirs - r.mine }
  if (gap('time') > 0 && gap('time') < 120) return `Train ${duration(gap('time') + 1)} more to win workout time.`
  if (gap('days') > 0) return `${plural(gap('days'), 'more day')} to draw level on days trained.`
  if (gap('volume') > 0) return `Lift ${kilos(gap('volume') + 1)} more to win total volume.`
  if (gap('time') > 0) return `${name} is ${duration(gap('time'))} ahead on workout time.`
  if (mine === rounds.length) return 'A clean sweep. Keep it that way.'
  return mine > theirs ? "You're winning. Keep it that way." : 'All level. The next workout decides it.'
}

function Bars({ round, me, them }: { round: Round; me: Standing; them: Standing }) {
  const { key, mine, theirs, winner } = round
  const most = Math.max(mine, theirs, 1)
  const percent = theirs ? Math.round((mine / theirs - 1) * 100) : 0
  const bar = (s: Standing, n: number, side: string) => <div className={`bar ${side}`}>
    <Avatar s={s} /><span className="track"><i style={{ width: `${(n / most) * 100}%` }} /></span><span className="amount">{show(key, n)}</span>
  </div>
  return <li>
    <h3>{TITLES[key]} {winner === 0 ? <span className="muted">Level</span>
      : percent !== 0 && <span className={winner > 0 ? 'up' : 'down'}><span aria-hidden="true">{winner > 0 ? '↑' : '↓'} </span><span className="sr">{winner > 0 ? 'You lead by' : 'You trail by'} </span>{Math.abs(percent)}%</span>}</h3>
    {bar(me, mine, 'me')}
    {bar(them, theirs, 'them')}
  </li>
}

/** Opens when `them` is set. */
export function Compare({ me, them, now, onClose }: { me: Standing; them?: Standing; now: Date; onClose: () => void }) {
  const dialog = useRef<HTMLDialogElement>(null)
  const [period, setPeriod] = useState<Period>('week')
  useEffect(() => { if (them) dialog.current?.showModal() }, [them])
  if (!them) return null

  const match = compare(me.member, them.member, period, now)
  const side = (s: Standing, name: string) => <div className="fighter"><Avatar s={s} /><b>{name}</b><span className="muted"><Flame />{plural(s.streak, 'week')}</span></div>
  return <dialog ref={dialog} className="compare" aria-labelledby="compare-title" onClose={onClose}
    onClick={e => { if (e.target === e.currentTarget) dialog.current?.close() }}>
    <div className="compare-body">
      <header><h2 id="compare-title">Comparison</h2><button type="button" className="link" onClick={() => dialog.current?.close()}>Done</button></header>
      <div className="pills" role="group" aria-label="Period">
        {PERIODS.map(([key, label]) => <button key={key} type="button" aria-pressed={period === key} onClick={() => setPeriod(key)}><span>{label}</span></button>)}
      </div>
      <div className="versus">
        {side(me, 'You')}
        <p className="match"><strong><span className="sr">Rounds won: you </span>{match.mine}<span aria-hidden="true"> – </span><span className="sr">, them </span>{match.theirs}</strong><span className="vs" aria-hidden="true">VS</span></p>
        {side(them, them.member.name)}
      </div>
      {period === 'week' && <p className="move">{nextMove(match, them.member.name)}</p>}
      <ol className="rounds">{match.rounds.map(r => <Bars key={r.key} round={r} me={me} them={them} />)}</ol>
    </div>
  </dialog>
}
