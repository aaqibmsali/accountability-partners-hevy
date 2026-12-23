import type { Standing } from './lib/scoring.ts'

// Pieces shared by the widget sizes.

export const plural = (n: number, word: string) => `${n} ${word}${n === 1 ? '' : 's'}`

function Flame() {
  return <svg className="flame" viewBox="0 0 24 24" aria-hidden="true"><path d="M12 2c1 4 6 6.5 6 12a6 6 0 0 1-12 0c0-2.2 1-3.8 2.2-5 .3 1.6 1 2.6 2 3C10 8.5 10.5 5 12 2Z" /></svg>
}

export function Dots({ s }: { s: Standing }) {
  return <span className="dots" aria-hidden="true">
    {s.trained.map((done, i) => <span key={i} className={`dot${done ? ' done' : ''}${i === s.today ? ' today' : ''}`} />)}
  </span>
}

export function StreakCount({ s }: { s: Standing }) {
  return <p className="streak"><Flame /><strong>{s.streak}</strong><span>week streak</span></p>
}
