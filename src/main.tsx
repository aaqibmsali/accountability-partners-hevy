import { StrictMode } from 'react'
import { createRoot } from 'react-dom/client'
import '@fontsource-variable/figtree'
import './styles.css'
import Demo from './Demo.tsx'
import Live from './Live.tsx'
import { Privacy } from './Privacy.tsx'

// `vite build --mode demo` makes a version that runs without the server.
const path = location.pathname
const page = import.meta.env.MODE === 'demo' || path === '/demo' ? <Demo /> : path === '/privacy' ? <Privacy /> : <Live />

createRoot(document.getElementById('root')!).render(<StrictMode>{page}</StrictMode>)
