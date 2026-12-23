const text = new TextEncoder()
const hex = (b: ArrayBuffer | Uint8Array) => [...new Uint8Array(b)].map(x => x.toString(16).padStart(2, '0')).join('')
const base64 = (b: Uint8Array) => btoa(String.fromCharCode(...b))
const bytes = (s: string) => Uint8Array.from(atob(s), c => c.charCodeAt(0))

export const random = () => hex(crypto.getRandomValues(new Uint8Array(24)))
export const sha256 = async (s: string) => hex(await crypto.subtle.digest('SHA-256', text.encode(s)))

/** Checks `Hevy-Signature`: sha256= and the hex HMAC of the raw body, keyed with the client secret. */
export async function isFromHevy(body: ArrayBuffer, signature: string | null, secret: string): Promise<boolean> {
  const sent = /^sha256=([0-9a-f]{64})$/i.exec(signature ?? '')?.[1]
  if (!sent) return false
  const key = await crypto.subtle.importKey('raw', text.encode(secret), { name: 'HMAC', hash: 'SHA-256' }, false, ['verify'])
  return crypto.subtle.verify('HMAC', key, Uint8Array.from(sent.match(/../g)!, h => parseInt(h, 16)), body)
}

// Hevy tokens are encrypted in the database, with a key made from the client secret.
async function tokenKey(secret: string) {
  const base = await crypto.subtle.importKey('raw', text.encode(secret), 'HKDF', false, ['deriveKey'])
  return crypto.subtle.deriveKey({ name: 'HKDF', hash: 'SHA-256', salt: new Uint8Array(), info: text.encode('hevy-tokens') }, base, { name: 'AES-GCM', length: 256 }, false, ['encrypt', 'decrypt'])
}
export async function seal(value: string, secret: string) {
  const iv = crypto.getRandomValues(new Uint8Array(12))
  return `${base64(iv)}.${base64(new Uint8Array(await crypto.subtle.encrypt({ name: 'AES-GCM', iv }, await tokenKey(secret), text.encode(value))))}`
}
export async function unseal(value: string, secret: string) {
  const [iv, data] = value.split('.').map(bytes)
  return new TextDecoder().decode(await crypto.subtle.decrypt({ name: 'AES-GCM', iv }, await tokenKey(secret), data))
}
