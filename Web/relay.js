// SPDX-License-Identifier: GPL-3.0-or-later
//
//  The meeting place. A Mac and its browsers can't always reach each other, so
//  both call here and this passes envelopes between them. It can't open one:
//  they're sealed before they arrive (line.js, Sealed.swift). It stores nothing.
//
//  To and from the Mac every message starts with who it's about (4 bytes) and
//  what it is (1 byte): 0 came, 1 a message, 2 left. From the Mac also 3: whether
//  pages from elsewhere may knock. A Muse Charm's page lives at Meta, not here.

import { DurableObject } from 'cloudflare:workers'

const AWAY = 4404, FULL = 4429, GUESTS = 8, BIG = 300 << 10
const hex = data => [...new Uint8Array(data)].map(b => b.toString(16).padStart(2, '0')).join('')

export default {
  async fetch(request, env) {
    const url = new URL(request.url), room = url.pathname.match(/^\/room\/([0-9a-f]{64})$/)?.[1]
    if (!room) return env.ASSETS.fetch(request)
    if (request.headers.get('Upgrade') !== 'websocket') return new Response('Only for Perch.', { status: 426 })
    // Somebody who knocks all day is sent away before a room even wakes.
    const knock = await env.KNOCKS?.limit({ key: request.headers.get('CF-Connecting-IP') ?? 'here' })
    if (knock && !knock.success) return new Response('Too often.', { status: 429 })
    // A room's name is the fingerprint of a secret only its Mac has, so nobody else can sit in the Mac's chair.
    const secret = request.headers.get('Authorization')?.replace(/^Bearer /, '')
    if (secret && hex(await crypto.subtle.digest('SHA-256', new TextEncoder().encode(secret))) !== room) return new Response('Not your room.', { status: 403 })
    const origin = request.headers.get('Origin')
    const isStranger = !secret && origin && origin !== url.origin
    const clean = new Request(`https://room/${secret ? 'mac' : isStranger ? 'stranger' : 'guest'}`, { headers: { Upgrade: 'websocket' } })
    return env.ROOMS.get(env.ROOMS.idFromName(room)).fetch(clean)
  },
}

export class Room extends DurableObject {
  constructor(ctx, env) {
    super(ctx, env)
    ctx.setWebSocketAutoResponse(new WebSocketRequestResponsePair('ping', 'pong'))
  }
  get mac() { return this.ctx.getWebSockets('mac').find(one => one.readyState === 1) }
  get guests() { return this.ctx.getWebSockets('guest').filter(one => one.readyState === 1) }
  tell(number, kind, body = new Uint8Array()) {
    const out = new Uint8Array(5 + body.byteLength)
    new DataView(out.buffer).setUint32(0, number)
    out[4] = kind
    out.set(new Uint8Array(body), 5)
    try { this.mac?.send(out) } catch {}
  }

  async fetch(request) {
    // Only while the Mac says so. They still have to prove themselves to it, like everybody.
    if (new URL(request.url).pathname === '/stranger' && !this.mac?.deserializeAttachment()?.isOpen) return new Response('Not from here.', { status: 403 })
    const [theirs, ours] = Object.values(new WebSocketPair()), back = new Response(null, { status: 101, webSocket: theirs })
    if (new URL(request.url).pathname === '/mac') {
      const old = this.ctx.getWebSockets('mac')
      this.ctx.acceptWebSocket(ours, ['mac'])
      for (const one of old) try { one.close(1000, 'Here again') } catch {}
      for (const one of this.guests) try { one.close(AWAY, 'Starting over') } catch {}
      return back
    }
    if (!this.mac || this.guests.length >= GUESTS) {
      ours.accept()
      ours.close(this.mac ? FULL : AWAY, this.mac ? 'Full' : 'The Mac is away')
      return back
    }
    const number = crypto.getRandomValues(new Uint32Array(1))[0]
    this.ctx.acceptWebSocket(ours, ['guest'])
    ours.serializeAttachment(number)
    this.tell(number, 0)
    return back
  }

  webSocketMessage(from, body) {
    if (typeof body === 'string') return
    if (!this.ctx.getTags(from).includes('mac')) return body.byteLength > BIG ? from.close(1009) : this.tell(from.deserializeAttachment(), 1, body)
    if (body.byteLength < 5) return
    const view = new DataView(body)
    if (view.getUint8(4) === 3) return from.serializeAttachment({ isOpen: view.byteLength > 5 && view.getUint8(5) === 1 })
    const to = this.guests.find(one => one.deserializeAttachment() === view.getUint32(0))
    if (view.getUint8(4) === 1) to?.send(body.slice(5))
    if (view.getUint8(4) === 2) to?.close(1000)
  }
  webSocketClose(from, code) { this.gone(from); try { from.close(code === 1006 || code === 1005 ? 1000 : code) } catch {} }
  webSocketError(from) { this.gone(from) }
  gone(from) {
    if (!this.ctx.getTags(from).includes('mac')) return this.tell(from.deserializeAttachment(), 2)
    if (!this.mac) for (const one of this.guests) try { one.close(AWAY, 'The Mac is away') } catch {}
  }
}
