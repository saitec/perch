// SPDX-License-Identifier: GPL-3.0-or-later
//
//  A pretend Mac for the checks here and in ESP32/. It's never part of the site.

import { webcrypto as crypto } from 'node:crypto'
import { Framer, base64, bytes, join, shake, typed } from './public/line.js'

const text = words => new TextEncoder().encode(words)

/** Does what Phones.swift does, with made-up news. */
export class Mac {
  constructor(site) { this.site = site }
  secret = base64(crypto.getRandomValues(new Uint8Array(32))); phones = new Map(); lines = new Map(); heard = []
  state = { name: 'Studio Mac', battery: 82, volume: .4, muted: false, dark: true, awake: false, apps: [], canTouch: true, canSee: true, turns: [], cards: [] }
  async room() { return Buffer.from(await crypto.subtle.digest('SHA-256', text(this.secret))).toString('hex') }
  invite(device = crypto.randomUUID().toUpperCase()) {
    const key = crypto.getRandomValues(new Uint8Array(32))
    this.phones.set(device, { key, isNew: true })
    return this.room().then(room => `${this.site}/#${new URLSearchParams({ v: 2, d: device, k: base64(key), m: this.state.name, r: room })}`)
  }
  /** Somebody types what glasses or a Muse Charm show. For a Charm, pages from elsewhere may knock. */
  async types(code, isCharm = true) {
    const { device, key } = await typed(code, await this.room())
    this.phones.set(device, { key: bytes(key), isNew: true })
    if (isCharm) this.knock(true)
  }
  knock(isOpen) { this.post(0, 3, new Uint8Array([isOpen ? 1 : 0])) }
  async call() {
    this.socket = new WebSocket(`${this.site.replace('http', 'ws')}/room/${await this.room()}`, { headers: { Authorization: `Bearer ${this.secret}` } })
    this.socket.binaryType = 'arraybuffer'
    this.socket.onmessage = ({ data }) => {
      if (typeof data === 'string') return
      const who = new DataView(data).getUint32(0), kind = new Uint8Array(data)[4], body = new Uint8Array(data).slice(5)
      if (kind === 0) this.meet(who)
      if (kind === 1) for (const one of this.lines.get(who)?.framer.add(body) ?? []) this.lines.get(who).take(one)
      if (kind === 2) this.lines.delete(who)
    }
    await new Promise((done, no) => { this.socket.onopen = done; this.socket.onerror = () => no(new Error('The Mac could not reach the relay')) })
  }
  post(who, kind, data = new Uint8Array()) { const head = new Uint8Array(5); new DataView(head.buffer).setUint32(0, who); head[4] = kind; this.socket.send(join(head, data)) }
  meet(who) {
    const waiting = []; let reader
    const one = { framer: new Framer(), take: data => reader ? (reader(data), reader = null) : waiting.push(data) }
    const next = () => new Promise(done => waiting.length ? done(waiting.shift()) : reader = done)
    this.lines.set(who, one)
    ;(async () => {
      const first = await next(), device = JSON.parse(new TextDecoder().decode(first)).device, phone = this.phones.get(device)
      if (!phone) { this.post(who, 2); return this.lines.delete(who) }
      waiting.unshift(first)
      let line
      try { line = await shake('mac', device, phone.key, data => this.post(who, 1, Framer.frame(data)), next) } catch { this.post(who, 2); return this.lines.delete(who) }
      let writing = Promise.resolve()
      one.say = (kind, body) => { writing = writing.then(async () => this.post(who, 1, Framer.frame(await line.seal(join(new Uint8Array([kind]), body))))) }
      one.tell = words => one.say(0, text(JSON.stringify(words)))
      let fresh
      if (phone.isNew) { fresh = crypto.getRandomValues(new Uint8Array(32)); one.tell({ welcome: { key: base64(fresh) } }) } else one.tell({ state: { _0: this.state } })
      while (this.lines.get(who) === one) {
        const words = JSON.parse(new TextDecoder().decode((await line.open(await next())).slice(1)))
        this.heard.push(words)
        if (words.kept) { this.phones.set(device, { key: fresh, isNew: false }); one.tell({ state: { _0: this.state } }) }
      }
    })().catch(() => {})
  }
  news(change) { Object.assign(this.state, structuredClone(change)); for (const one of this.lines.values()) one.tell?.({ state: { _0: this.state } }) }
  picture(data) { for (const one of this.lines.values()) one.say?.(1, data) }
  has(name) { return this.heard.findLast(one => name in one)?.[name] }
}
