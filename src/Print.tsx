import type { ReactNode } from 'react'
import type { Photo } from './lib/streaks.ts'

/** An instant photo: a white-framed print that can develop as it appears. */
export function Print({ photo, alt, caption, note, developing = false }: { photo: Photo; alt: string; caption: ReactNode; note: ReactNode; developing?: boolean }) {
  return <figure className={developing ? 'print developing' : 'print'}>
    <span className="film"><img src={photo.src} alt={alt} width={480} height={480} /></span>
    <figcaption><b>{caption}</b><span>{note}</span></figcaption>
  </figure>
}

export function CameraIcon() {
  return <svg className="icon" viewBox="0 0 24 24" aria-hidden="true"><path d="M4 8h3l2-3h6l2 3h3v11H4zM12 16.5a3.5 3.5 0 1 0 0-7 3.5 3.5 0 0 0 0 7Z" /></svg>
}
