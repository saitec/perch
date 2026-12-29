// SPDX-License-Identifier: GPL-3.0-or-later
//
//  The browser's end of the private line. The same steps as Sealed.swift, with
//  the browser's own cryptography: fresh X25519 keys proven with the shared
//  key, HKDF for one key each way, AES-GCM and a number that only goes up.

const text = words => new TextEncoder().encode(words)
export const join = (...parts) => {
  const out = new Uint8Array(parts.reduce((sum, one) => sum + one.length, 0))
  let at = 0
  for (const one of parts) { out.set(one, at); at += one.length }
  return out
}
const size = count => { const out = new Uint8Array(4); new DataView(out.buffer).setUint32(0, count); return out }
export const base64 = data => btoa(String.fromCharCode(...data))
export const bytes = words => Uint8Array.from(atob(words.replaceAll('-', '+').replaceAll('_', '/')), one => one.charCodeAt(0))
const PHONE = text('perch 2 phone'), MAC = text('perch 2 mac')

async function sign(shared, ...parts) {
  const key = await crypto.subtle.importKey('raw', shared, { name: 'HMAC', hash: 'SHA-256' }, false, ['sign'])
  return new Uint8Array(await crypto.subtle.sign('HMAC', key, join(...parts.flatMap(one => [size(one.length), one]))))
}
const same = (a, b) => a.length === b.length && a.reduce((sum, one, at) => sum | (one ^ b[at]), 0) === 0

/** One sealed line. `side` is 'phone' in a browser; the check plays the 'mac'. */
export async function shake(side, device, shared, send, receive) {
  const mine = await crypto.subtle.generateKey({ name: 'X25519' }, false, ['deriveBits']), open = new Uint8Array(await crypto.subtle.exportKey('raw', mine.publicKey))
  const isMac = side === 'mac', name = text(device), hello = async proof => send(text(JSON.stringify({ device, key: base64(open), proof: base64(proof) })))
  if (!isMac) await hello(await sign(shared, PHONE, name, open))
  const answer = JSON.parse(new TextDecoder().decode(await receive())), theirs = bytes(answer.key), phone = isMac ? theirs : open, mac = isMac ? open : theirs
  if (!same(await sign(shared, ...(isMac ? [PHONE, name, theirs] : [MAC, name, open, theirs])), bytes(answer.proof))) throw new Error('refused')
  if (isMac) await hello(await sign(shared, MAC, name, theirs, open))

  const other = await crypto.subtle.importKey('raw', theirs, { name: 'X25519' }, false, [])
  const secret = await crypto.subtle.importKey('raw', await crypto.subtle.deriveBits({ name: 'X25519', public: other }, mine.privateKey, 256), 'HKDF', false, ['deriveKey'])
  const key = way => crypto.subtle.deriveKey({ name: 'HKDF', hash: 'SHA-256', salt: shared, info: join(way, phone, mac) }, secret, { name: 'AES-GCM', length: 256 }, false, ['encrypt', 'decrypt'])
  const [out, back] = await Promise.all(isMac ? [key(MAC), key(PHONE)] : [key(PHONE), key(MAC)])
  let sent = 0n, received = 0n
  const nonce = count => { const iv = new Uint8Array(12); new DataView(iv.buffer).setBigUint64(4, count); return { name: 'AES-GCM', iv } }
  return {
    seal: async data => new Uint8Array(await crypto.subtle.encrypt(nonce(sent++), out, data)),
    open: async data => new Uint8Array(await crypto.subtle.decrypt(nonce(received++), back, data)),
  }
}

/** Cuts a stream back into messages. Each starts with its length in four bytes. */
export class Framer {
  rest = new Uint8Array()
  static frame = data => join(size(data.length), data)
  add(data) {
    this.rest = join(this.rest, data)
    const out = []
    while (this.rest.length >= 4) {
      const long = new DataView(this.rest.buffer, this.rest.byteOffset).getUint32(0)
      if (long > 16 << 20) throw new Error('too big')
      if (this.rest.length < 4 + long) break
      out.push(this.rest.slice(4, 4 + long))
      this.rest = this.rest.slice(4 + long)
    }
    return out
  }
}

/** What the square code holds. It travels behind the #, which browsers never send anywhere. */
export function invite(link) {
  const facts = new URLSearchParams(link.split('#')[1] ?? ''), value = name => facts.get(name) ?? ''
  try {
    const key = bytes(value('k'))
    if (key.length !== 32 || !/^[0-9A-F-]{36}$/i.test(value('d')) || !/^[0-9a-f]{64}$/.test(value('r'))) return null
    return { device: value('d'), key: base64(key), room: value('r'), name: value('m').slice(0, 40) || 'Mac' }
  } catch { return null }
}

/** Glasses and a Muse Charm show twelve signs and somebody types them on the Mac. None looks like
    another. The same as Invite.typed in Sealed.swift. Slow on purpose, so guessing them all takes longer than they live. */
export const SIGNS = '23456789ACEHKLTX'
export async function typed(code, room, name) {
  const start = await crypto.subtle.importKey('raw', text(code), 'PBKDF2', false, ['deriveBits'])
  const made = new Uint8Array(await crypto.subtle.deriveBits({ name: 'PBKDF2', hash: 'SHA-512', salt: text(`perch charm ${room}`), iterations: 400000 }, start, 384))
  const hex = [...made.slice(32)].map(one => one.toString(16).padStart(2, '0')).join('').toUpperCase()
  return { device: hex.replace(/^(.{8})(.{4})(.{4})(.{4})(.{12})$/, '$1-$2-$3-$4-$5'), key: base64(made.slice(0, 32)), room, name: name || 'Mac' }
}

/** On the glasses the same page address shows less, and it keeps its own Mac. */
const onGlasses = /\/glasses\//.test(globalThis.location?.pathname ?? ''), store = onGlasses ? 'perch glasses' : 'perch'
const load = () => { try { return JSON.parse(localStorage.getItem(store)) } catch { return null } }
// Some places a page can live in keep nothing. Then it knows its Mac until it closes.
const save = home => { try { if (home) localStorage.setItem(store, JSON.stringify(home)); else localStorage.removeItem(store) } catch {} }

/** Stays connected to one Mac and says what changed. status: none, looking, on, away, refused. */
export class Link {
  home = load(); status = 'none'; state = { turns: [], cards: [] }; refusals = 0; wait = 1000
  constructor(told, base = location.origin) { this.told = told; this.base = base }

  pair(home) { save(home); this.home = home; this.start() }
  forget() { save(null); this.home = null; this.stop(); this.become('none') }
  become(status) { if (this.status !== status) { this.status = status; this.told() } }
  start() { this.stop(); this.refusals = 0; this.wait = 1000; if (this.home) { this.become('looking'); this.call() } }
  stop() { clearTimeout(this.timer); clearInterval(this.beat); const old = this.socket; this.socket = null; old?.close() }

  call() {
    // After the first time the key changes. Until the Mac has used the new one, the old one gets a turn too.
    const { room, device, key, old } = this.home, shared = bytes(old && this.refusals % 2 ? old : key)
    const socket = this.socket = new WebSocket(`${this.base.replace(/^http/, 'ws')}/room/${room}`), framer = new Framer(), waiting = []
    socket.binaryType = 'arraybuffer'
    let line, reader, asked = false, work = Promise.resolve()
    const post = data => { if (socket.readyState === 1) socket.send(Framer.frame(data)) }
    const receive = () => new Promise(done => { if (waiting.length) done(waiting.shift()); else reader = done })
    // One after the other, so the numbers stay in step.
    this.write = body => { work = work.then(async () => post(await line.seal(body))).catch(() => socket.close()) }
    let reading = Promise.resolve()
    socket.onopen = async () => {
      try {
        asked = true
        line = await shake('phone', device, shared, post, receive)
        this.send({ hello: { name: call() } })
        for (const one of waiting.splice(0)) take(one)
      } catch { socket.close() }
    }
    const take = data => { reading = reading.then(async () => this.hear(await line.open(data))).catch(() => socket.close()) }
    socket.onmessage = event => {
      if (typeof event.data === 'string') return
      try { for (const one of framer.add(new Uint8Array(event.data))) { if (line) take(one); else if (reader) { reader(one); reader = null } else waiting.push(one) } } catch { socket.close() }
    }
    this.beat = setInterval(() => socket.readyState === 1 && socket.send('ping'), 25000)
    socket.onclose = event => {
      if (this.socket !== socket) return
      clearInterval(this.beat)
      // Somebody answered the door and said no, every time: this browser was removed on the Mac.
      if (asked && !line && event.code === 1000) this.refusals++
      this.become(this.refusals >= 4 ? 'refused' : event.code === 4404 || this.status === 'away' ? 'away' : 'looking')
      // Whoever was told may have hung up for good.
      if (this.socket !== socket) return
      this.timer = setTimeout(() => this.call(), line ? 300 : this.wait)
      this.wait = line ? 1000 : Math.min(this.wait * 1.6, 8000)
    }
  }
  send(words) { this.write?.(join(new Uint8Array([0]), text(JSON.stringify(words)))) }

  hear(data) {
    const body = data.slice(1)
    if (data[0] === 1) { this.screen?.(new Blob([body], { type: 'image/jpeg' })); return this.send({ seen: {} }) }
    const words = JSON.parse(new TextDecoder().decode(body))
    if (words.welcome) {
      this.home = { ...this.home, old: this.home.key, key: words.welcome.key }
      save(this.home)
      this.send({ kept: {} })
    }
    if (words.trouble) this.trouble?.(words.trouble._0)
    if (words.state) {
      this.state = words.state._0
      const { old, isNew, ...home } = this.home
      if (old || isNew || home.name !== this.state.name) { this.home = { ...home, name: this.state.name }; save(this.home) }
      this.refusals = 0
      this.status = 'on'
      this.told()
    }
  }
}
/** How this browser introduces itself on the Mac. */
function call() {
  const about = globalThis.navigator?.userAgent ?? ''
  return onGlasses ? 'Glasses' : /Muse Charm/.test(about) ? 'Muse Charm' : /iPhone/.test(about) ? 'iPhone' : /iPad/.test(about) ? 'iPad' : /Android/.test(about) ? 'Android' : /Macintosh/.test(about) ? 'Mac browser' : /Windows/.test(about) ? 'Windows' : 'Browser'
}
