import { useEffect, useRef, useState, type ChangeEvent } from 'react'
import { CameraIcon, Print } from './Print.tsx'
import { PHOTO_HOURS, squarePhoto } from './lib/photos.ts'

/** Take one instant photo after a workout. Opens when mounted. */
export function Snap({ workout, sample, onShare, onClose }: { workout: string; sample: string; onShare: (src: string) => void; onClose: () => void }) {
  const dialog = useRef<HTMLDialogElement>(null)
  const camera = useRef<HTMLInputElement>(null)
  const [src, setSrc] = useState<string>()
  const [error, setError] = useState('')
  useEffect(() => { dialog.current?.showModal() }, [])
  const close = () => dialog.current?.close()

  const onPick = async (e: ChangeEvent<HTMLInputElement>) => {
    const file = e.target.files?.[0]
    // So picking the same picture again still counts as a change.
    e.target.value = ''
    if (!file) return
    try {
      setSrc(await squarePhoto(file))
      setError('')
    } catch {
      setError("That picture couldn't be opened. Try a JPEG or PNG.")
    }
  }

  return <dialog ref={dialog} className="snap" aria-labelledby="snap-title" onClose={onClose}>
    <header><h2 id="snap-title">{src ? 'Your photo' : 'Workout done'}</h2><button type="button" className="link" onClick={close}>Not now</button></header>
    <input ref={camera} type="file" accept="image/*" capture="environment" hidden onChange={onPick} />
    {src
      ? <Print key={src} photo={{ src, at: '' }} alt="The photo you just took" caption={workout} note="Just now" developing />
      : <button type="button" className="print empty" onClick={() => camera.current?.click()}>
        <span className="film"><CameraIcon /></span><span className="blank">Take a photo</span>
      </button>}
    <p className="muted">{src ? `Your partners can see it for ${PHOTO_HOURS} hours. Then it's gone.` : 'One quick photo to show your partners you showed up.'}</p>
    <p className="error" role="alert">{error}</p>
    {src
      ? <><button type="button" className="primary" onClick={() => { onShare(src); close() }}>Share with partners</button>
        <button type="button" className="secondary" onClick={() => setSrc(undefined)}>Retake</button></>
      : <button type="button" className="secondary" onClick={() => setSrc(sample)}>Use a sample photo</button>}
  </dialog>
}
