import type { ReactNode } from 'react'

// Mock phone home screens for showing the small and medium widgets in place.
// Icons are generic drawings, not real apps' logos.

const APPS = {
  Phone: ['#2fb457', 'M7 4 5 6c0 7 6 13 13 13l2-2-4-3-2 1.5c-2-1-3.5-2.5-4.5-4.5L11 9 8 4Z'],
  Messages: ['#2fb457', 'M4 5h16v11H10l-4 4v-4H4Z'],
  Mail: ['#2b7de9', 'M3 6h18v12H3zM3 7l9 7 9-7'],
  Browser: ['#2b7de9', 'M12 3a9 9 0 1 0 0 18 9 9 0 0 0 0-18ZM3 12h18M12 3c5 5 5 13 0 18M12 3c-5 5-5 13 0 18'],
  Photos: ['#d9822b', 'M4 5h16v14H4zM4 16l5-5 4 4 3-3 4 4M15 9h.01'],
  Camera: ['#5b5f66', 'M3 8h4l2-3h6l2 3h4v11H3zM12 16a3 3 0 1 0 0-6 3 3 0 0 0 0 6Z'],
  Maps: ['#2a9d77', 'M12 21s7-6.5 7-12a7 7 0 0 0-14 0c0 5.5 7 12 7 12ZM12 11h.01'],
  Music: ['#d6404f', 'M9 18V6l10-2v12M9 18a2.5 2.5 0 1 1-5 0 2.5 2.5 0 0 1 5 0ZM19 16a2.5 2.5 0 1 1-5 0 2.5 2.5 0 0 1 5 0Z'],
  Weather: ['#3a8fd0', 'M7 18h10a4 4 0 0 0 0-8 6 6 0 0 0-11 2 3 3 0 0 0 1 6Z'],
  Notes: ['#c99a1e', 'M6 3h12v18H6zM9 8h6M9 12h6M9 16h3'],
  Clock: ['#3c3f45', 'M12 3a9 9 0 1 0 0 18 9 9 0 0 0 0-18ZM12 7v5l3 2'],
  Settings: ['#6b7078', 'M4 7h9M17 7h3M15 5v4M4 17h3M11 17h9M9 15v4M4 12h16'],
} as const
type AppName = keyof typeof APPS

function App({ name, label = true }: { name: AppName; label?: boolean }) {
  const [color, path] = APPS[name]
  return <span className="app" aria-hidden="true">
    <span className="app-icon" style={{ background: color }}><svg viewBox="0 0 24 24"><path d={path} /></svg></span>
    {label && name}
  </span>
}

function StatusIcons() {
  return <svg className="status-icons" viewBox="0 0 62 14" aria-hidden="true">
    <path d="M1 9h2v4H1zM5 7h2v6H5zM9 4h2v9H9zM13 1h2v12h-2z" />
    <path d="M27 13l-7-8a11 11 0 0 1 14 0Z" />
    <rect x="39.5" y="1.5" width="19" height="11" rx="3" fill="none" stroke="currentColor" /><rect x="41" y="3" width="13" height="8" rx="1.5" /><path d="M60 5v4h1V5z" />
  </svg>
}

type Props = { os: 'ios' | 'android'; date: string; medium: ReactNode; small: ReactNode }

export function Phone({ os, date, medium, small }: Props) {
  const ios = os === 'ios'
  const slot = (widget: ReactNode, size: string) => <div className={`slot ${size}`}>{widget}{ios && <span aria-hidden="true">Partners</span>}</div>
  const apps = (names: AppName[]) => names.map(n => <App key={n} name={n} />)
  const pair = <>{slot(small, 'slot-small')}<div className="quad">{apps(ios ? ['Weather', 'Maps', 'Notes', 'Clock'] : ['Photos', 'Maps', 'Music', 'Clock'])}</div></>

  return <figure className="phone-wrap">
    <div className={`phone ${os}`}>
      <div className="status" aria-hidden="true"><span>7:02</span><i className="lens" /><StatusIcons /></div>
      {!ios && <p className="glance" aria-hidden="true">{date}</p>}
      <div className="springboard">
        {ios ? <>{slot(medium, 'slot-medium')}{pair}{apps(['Photos', 'Camera', 'Mail', 'Settings'])}</>
          : <>{pair}{slot(medium, 'slot-medium')}</>}
      </div>
      <div className="dock" aria-hidden="true">{(['Phone', 'Messages', 'Browser', ios ? 'Music' : 'Camera'] as AppName[]).map(n => <App key={n} name={n} label={false} />)}</div>
      {!ios && <div className="search" aria-hidden="true"><svg viewBox="0 0 24 24"><path d="M20 20l-5-5M17 10.5a6.5 6.5 0 1 1-13 0 6.5 6.5 0 0 1 13 0Z" /></svg>Search</div>}
      <i className="home-bar" />
    </div>
    <figcaption>{ios ? 'iPhone' : 'Android'}</figcaption>
  </figure>
}
