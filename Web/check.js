// SPDX-License-Identifier: GPL-3.0-or-later
//
//  Uses the web app like a visitor would: the real relay, a real browser and a
//  pretend Mac. `npm run check` fails with one plain sentence. Pictures go to shots/.

import { spawn } from 'node:child_process'
import { mkdirSync } from 'node:fs'
import { createServer, request } from 'node:http'
import { createRequire } from 'node:module'
import { webcrypto as crypto } from 'node:crypto'
import { readFileSync } from 'node:fs'
import { Framer, base64, bytes, join, shake, typed } from './public/line.js'
import { all as shelves } from './public/ideas.js'

const { chromium } = createRequire(import.meta.url)('playwright')
const port = 8791, site = `http://127.0.0.1:${port}`, shots = new URL('shots/', import.meta.url).pathname
const wait = time => new Promise(done => setTimeout(done, time)), text = words => new TextEncoder().encode(words)
const sure = (fact, words) => { if (!fact) throw new Error(words); console.log('  ✓', words) }
async function until(test, words, time = 8000) {
  for (const end = Date.now() + time; Date.now() < end; await wait(50)) if (await test()) return console.log('  ✓', words)
  throw new Error(words)
}

/** Does what Phones.swift does, with made-up news. */
class Mac {
  secret = base64(crypto.getRandomValues(new Uint8Array(32))); phones = new Map(); lines = new Map(); heard = []
  state = { name: 'Studio Mac', battery: 82, volume: .4, muted: false, dark: true, awake: false, apps: [], canTouch: true, canSee: true, turns: [], cards: [] }
  async room() { return Buffer.from(await crypto.subtle.digest('SHA-256', text(this.secret))).toString('hex') }
  invite(device = crypto.randomUUID().toUpperCase()) {
    const key = crypto.getRandomValues(new Uint8Array(32))
    this.phones.set(device, { key, isNew: true })
    return this.room().then(room => `${site}/#${new URLSearchParams({ v: 2, d: device, k: base64(key), m: this.state.name, r: room })}`)
  }
  /** Somebody types what glasses or a Muse Charm show. For a Charm, pages from elsewhere may knock. */
  async types(code, isCharm = true) {
    const { device, key } = await typed(code, await this.room())
    this.phones.set(device, { key: bytes(key), isNew: true })
    if (isCharm) this.knock(true)
  }
  knock(isOpen) { this.post(0, 3, new Uint8Array([isOpen ? 1 : 0])) }
  async call() {
    this.socket = new WebSocket(`ws://127.0.0.1:${port}/room/${await this.room()}`, { headers: { Authorization: `Bearer ${this.secret}` } })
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

const server = spawn('npx', ['wrangler', 'dev', '--port', port, '--ip', '127.0.0.1', '--show-interactive-dev-session=false', '--log-level=warn'], { cwd: new URL('.', import.meta.url).pathname, detached: true, stdio: ['ignore', 'inherit', 'inherit'], env: { ...process.env, CI: '1', WRANGLER_SEND_METRICS: 'false' } })
let browser, worked = false
try {
  await until(() => fetch(site).then(one => one.ok, () => false), 'The site is up', 60000)
  browser = await chromium.launch()
  mkdirSync(shots, { recursive: true })
  const errors = [], calls = []
  const visitor = async (width, height, more = {}) => {
    const context = await browser.newContext({ viewport: { width, height }, deviceScaleFactor: 2, ...more }), page = await context.newPage()
    page.on('pageerror', error => errors.push(error.message))
    page.on('console', note => note.type() === 'error' && errors.push(note.text()))
    page.on('request', one => calls.push(one.url()))
    return page
  }
  // A browser under test has no ears, so it gets some.
  const ears = () => { globalThis.SpeechRecognition = globalThis.webkitSpeechRecognition = class { start() { setTimeout(() => this.onresult({ results: [[{ transcript: 'please turn the kitchen lights off' }]] }), 50) } stop() { this.onend() } } }
  const phone = await visitor(393, 852, { hasTouch: true, isMobile: true }), laptop = await visitor(1280, 800)
  await phone.addInitScript(ears)
  const shot = async name => { await wait(900); await phone.screenshot({ path: `${shots}web-${name}.png` }); await laptop.screenshot({ path: `${shots}web-${name}-laptop.png` }) }
  const both = act => Promise.all([phone, laptop].map(act)), says = page => page.locator('#say').textContent()

  console.log('Coming in')
  await both(page => page.goto(site))
  await shot('hello')
  const mac = new Mac()
  await mac.call()
  const first = await mac.invite()
  await phone.goto(first)
  await laptop.goto(await mac.invite())
  await until(() => !phone.url().includes('#') && !laptop.url().includes('#'), 'The key leaves the address bar')
  sure(await says(phone) === 'Is Studio Mac yours?', 'A link never connects by itself')
  sure(mac.lines.size === 0, 'Nothing was sent before the yes')
  await shot('invite')
  await both(page => page.getByRole('button', { name: 'Yes' }).click())
  await both(page => page.locator('body[data-mood=idle] #ask:not([hidden])').waitFor())
  sure([...mac.phones.values()].every(one => !one.isNew), 'Both sides changed the key')
  sure(calls.every(one => !one.includes('k=')), 'No key went over the network')
  await shot('ask')

  console.log('One order')
  await phone.getByLabel('Ask your Mac').fill('Turn today’s screenshots into one PDF')
  await phone.getByRole('button', { name: 'Send' }).click()
  await until(() => mac.has('ask')?._0 === 'Turn today’s screenshots into one PDF', 'The Mac got the words')
  const id = crypto.randomUUID().toUpperCase(), turn = { id, ask: 'Turn today’s screenshots into one PDF', answer: '', state: 'working', began: 0, trail: [], files: [], step: 'Making the PDF' }
  mac.news({ turns: [turn] })
  await until(async () => await says(phone) === 'Making the PDF', 'The browser shows the step')
  await shot('working')
  sure(await phone.locator('#sky').count() === 1, 'The sky is a living one')
  await phone.getByRole('button', { name: 'Stop' }).click()
  await until(() => mac.has('stop')?._0 === id, 'Stop stops it')
  mac.news({ cards: [{ id: crypto.randomUUID().toUpperCase(), title: 'Run this command?', detail: 'git push origin main', offersAlways: true }] })
  await until(async () => await says(phone) === 'Run this command?', 'A question comes to the front')
  await shot('asking')
  const top = one => phone.locator(one).evaluate(it => it.getBoundingClientRect().top)
  sure(await top('#whole') < await top('#chips'), 'The command comes before the yes')
  await phone.getByRole('button', { name: 'Yes' }).click()
  await until(() => mac.has('reply')?._1 === 'yes', 'The yes arrived')
  Object.assign(turn, { state: 'done', step: undefined, answer: 'Your PDF is ready\n\nIt has **12 pages** and sits in Screenshots.pdf.', files: ['/x/Screenshots.pdf'], mess: { windows: 2, files: 1, undo: false } })
  mac.news({ cards: [], turns: [turn] })
  await until(async () => await says(phone) === 'Your PDF is ready', 'The result is here')
  await shot('done')

  console.log('Tidying up')
  const lines = await phone.locator('#chips > *').evaluateAll(all => new Set(all.map(one => Math.round(one.getBoundingClientRect().top))).size)
  sure(lines === 1, 'The choices fit on one line')
  await phone.getByRole('button', { name: 'Read it all' }).click()
  sure((await phone.locator('#whole').textContent()).includes('12 pages'), 'The rest is one tap away')
  await phone.getByRole('button', { name: 'Read it all' }).click()
  await phone.getByRole('button', { name: 'Close' }).click()
  await until(() => mac.has('tidy')?._1 === 'windows' && mac.has('tidy')._0 === id, 'Close closes the windows')
  mac.news({ turns: [{ ...turn, mess: { windows: 0, files: 1, undo: false } }] })
  await phone.getByRole('button', { name: 'Delete' }).click()
  await until(() => mac.has('tidy')?._1 === 'files', 'Delete takes the files')
  mac.news({ turns: [{ ...turn, mess: { windows: 0, files: 0, undo: true } }] })
  await phone.getByRole('button', { name: 'Undo' }).click()
  await until(() => mac.has('tidy')?._1 === 'undo', 'Undo brings them back')

  console.log('Talking')
  await phone.getByRole('button', { name: 'Talk to your Mac' }).click()
  await until(async () => await says(phone) === 'the kitchen lights off', 'Tapping the petals listens')
  await shot('talk')
  await phone.getByRole('button', { name: 'Send' }).click()
  await until(() => mac.has('ask')?._0 === 'please turn the kitchen lights off', 'And sends what it heard')

  console.log('Ideas')
  // The Web folder also lives on its own, in the copy Cloudflare makes.
  let swift = ''
  try { swift = readFileSync(new URL('../Sources/PerchKit/Ideas.swift', import.meta.url), 'utf8') } catch {}
  if (swift) {
    const list = swift.split('static let all = [')[1].split('/// What you asked')[0]
    sure([...list.matchAll(/(?:Shelf|Idea)\("([^"]+)"(?:, "([^"]+)")?/g)].map(([one, a, b]) => one.startsWith('Shelf') ? a : b).join() === shelves.flatMap(one => [one.name, ...one.ideas.map(idea => idea.words)]).join(), 'The same ideas as on the Mac')
  }
  const lit = page => page.locator('.column .on').textContent()
  mac.news({ turns: [] })
  sure(!await phone.locator('#ideas').isVisible(), 'They wait until somebody reaches for them')
  await phone.getByRole('button', { name: 'Ideas' }).click()
  sure(await lit(phone) === 'Tidy my desktop', 'One touch opens them')
  const places = () => phone.evaluate(() => [...document.querySelectorAll('.rail button')].map(one => { const box = one.getBoundingClientRect(); return Math.round(box.left + box.width / 2) })), were = await places()
  sure(were.every(one => one > 20 && one < 373), 'All the shelves are in view')
  const drag = async (x, y) => { const box = await phone.locator('#ideas').boundingBox(), a = box.x + box.width / 2, b = box.y + 90; await phone.mouse.move(a, b); await phone.mouse.down(); await phone.mouse.move(a + x, b + y, { steps: 6 }); await phone.mouse.up() }
  await drag(-70, 0)
  sure(await lit(phone) === 'Sum up this page', 'A swipe goes to the next shelf')
  await wait(250)
  sure((await places()).join() === were.join(), 'And they stay where they are')
  await drag(0, -60)
  sure(await lit(phone) === 'Google today\'s news', 'And up to the next one')
  await shot('ideas')
  await drag(0, -30)
  sure(await phone.locator('#ideas').isVisible(), 'Half a swipe isn’t a tap')
  sure(mac.has('ask')._0 === 'please turn the kitchen lights off', 'Swiping sends nothing')
  await phone.locator('.column .on').click()
  await until(() => mac.has('ask')._0 === 'Google today\'s news', 'A tap sends it')
  sure(!await phone.locator('#ideas').isVisible(), 'And puts them away')
  mac.news({ turns: [{ ...turn, ask: 'Mute' }] })
  await laptop.locator('#words').focus()
  await laptop.keyboard.press('ArrowDown')
  await until(async () => await lit(laptop) === 'Mute', 'What you asked before comes first')
  await laptop.keyboard.press('ArrowRight'); await laptop.keyboard.press('ArrowDown')
  sure(await lit(laptop) === 'Screenshots to PDF', 'Arrows go along them')
  await laptop.keyboard.press('Escape')
  sure(!await laptop.locator('#ideas').isVisible(), 'Escape puts them away')
  await laptop.keyboard.press('ArrowDown')
  await laptop.keyboard.type('h')
  sure(!await laptop.locator('#ideas').isVisible() && await laptop.locator('#words').inputValue() === 'h', 'So does typing')
  await laptop.locator('#words').fill('')
  await laptop.keyboard.press('ArrowDown')
  await laptop.locator('.column .on').waitFor()
  mac.news({ cards: [{ id: crypto.randomUUID().toUpperCase(), title: 'Go on?', detail: '', offersAlways: false }] })
  await until(async () => await says(laptop) === 'Go on?' && !await laptop.locator('#ideas').isVisible(), 'A question goes before them')
  mac.news({ cards: [], turns: [turn] })

  console.log('Looking')
  await phone.getByRole('button', { name: 'See your Mac' }).click()
  await until(() => mac.has('watch')?.width > 300, 'The screen starts')
  mac.picture(new Uint8Array(await laptop.screenshot({ type: 'jpeg', quality: 60 })))
  await phone.locator('#view[src^=blob]').waitFor()
  await until(() => mac.has('seen'), 'The picture came through')
  await phone.locator('#view').click()
  await until(() => mac.has('touch')?._0.click, 'A tap clicks on the Mac')
  await shot('screen')
  await phone.getByRole('button', { name: 'Close', exact: true }).last().click()

  console.log('Breaking in')
  const room = await mac.room(), knock = (where, headers = {}) => new Promise(done => {
    const line = new WebSocket(`ws://127.0.0.1:${port}/room/${where}`, { headers })
    line.binaryType = 'arraybuffer'
    line.onopen = () => done(line); line.onerror = () => done(null)
  })
  const over = line => new Promise(done => { line.onclose = event => done(event.code); setTimeout(() => done(0), 8000) })
  sure(!await knock(room, { Authorization: 'Bearer nope' }), 'Nobody else can sit in the Mac’s chair')
  sure(!await knock(room, { Origin: 'https://evil.example' }), 'Another site can’t use this one')
  sure(!await knock(room, { Origin: 'null' }), 'Nor can a page that hides where it’s from')
  sure(!await knock('nonsense'), 'A room needs a proper name')
  const empty = await knock('0'.repeat(64))
  sure(await over(empty) === 4404, 'An empty room is just empty')
  const before = mac.heard.length, stranger = await knock(room)
  stranger.send(Framer.frame(text(JSON.stringify({ device: crypto.randomUUID().toUpperCase(), key: base64(new Uint8Array(32)), proof: base64(new Uint8Array(32)) }))))
  sure(await over(stranger) === 1000, 'Knowing the room isn’t enough')
  const known = [...mac.phones.keys()][0], liar = await knock(room)
  liar.send(Framer.frame(text(JSON.stringify({ device: known, key: base64(new Uint8Array(32)), proof: base64(new Uint8Array(32)) }))))
  sure(await over(liar) === 1000, 'Nor is knowing the phone')
  const big = await knock(room)
  big.send(new Uint8Array(400 << 10))
  sure(await over(big) === 1009, 'Something huge is turned away')
  const crowd = []
  for (let i = 0; i < 9; i++) crowd.push(await knock(room))
  sure((await Promise.race(crowd.map(over))) === 4429, 'A crowd can’t pile up')
  for (const one of crowd) one.close()
  sure(mac.heard.length === before, 'None of them was heard')
  sure(await phone.locator('#ask').isVisible(), 'And the phone never noticed')
  const thief = await visitor(393, 852)
  await thief.goto(first)
  await thief.getByRole('button', { name: 'Yes' }).click()
  await until(async () => await says(thief) === 'Scan again', 'A used code opens nothing', 40000)
  await thief.close()

  // The Web folder also lives on its own, and then there's no Charm to try.
  let blank = ''
  try { blank = readFileSync(new URL('../Charm/Perch.html', import.meta.url), 'utf8') } catch {}
  if (blank) {
    console.log('A Muse Charm')
    // Its page comes from Meta, so here it comes from somewhere else too. Muse leaves words for it there.
    let words = null
    const away = createServer((asked, answer) => {
      if (asked.url === '/actions') { answer.setHeader('Content-Type', 'application/json').end(JSON.stringify({ words })); words = null } else answer.setHeader('Content-Type', 'text/html').end(blank.replace('data-site="" data-room="" data-mac=""', `data-site="${site}" data-room="${room}" data-mac="Studio Mac"`))
    }).listen(port + 1, '127.0.0.1')
    const charm = await visitor(480, 480, { hasTouch: true, userAgent: 'Mozilla/5.0 (Linux; Android 16) Muse Charm' }), signs = async page => (await page.locator('#whole.signs').textContent()).replace(/\s/g, '')
    const hold = async time => { const box = await charm.locator('#yes').boundingBox(); await charm.mouse.move(box.x + 100, box.y + 40); await charm.mouse.down(); await wait(time); await charm.mouse.up() }
    await charm.goto(`http://127.0.0.1:${port + 1}/`)
    const code = await signs(charm)
    sure(/^[2-9ACEHKLTX]{12}$/.test(code), 'It shows a code to type on the Mac')
    await wait(900)
    await charm.screenshot({ path: `${shots}charm-code.png` })
    const heard = mac.heard.length
    await wait(1500)
    sure(mac.heard.length === heard && await signs(charm) === code, 'Until then the meeting place keeps it out')
    await mac.types(code)
    await until(async () => await says(charm) === 'Just talk', 'Typed, and it’s in', 15000)
    sure(mac.has('hello').name === 'Muse Charm', 'It says what it is')
    words = 'Fix the failing test'
    await until(async () => await charm.locator('#whole').textContent() === 'Fix the failing test', 'What you told Muse is on the screen')
    await wait(1200)
    sure(mac.has('ask')?._0 !== 'Fix the failing test', 'And stays there')
    await hold(900)
    await until(() => mac.has('ask')?._0 === 'Fix the failing test', 'Until you hold the button')
    mac.news({ cards: [{ id: crypto.randomUUID().toUpperCase(), title: 'Push it?', detail: 'git push', offersAlways: false }] })
    await charm.locator('#stage[data-mood=asking]').waitFor()
    await charm.locator('#no').click()
    await until(() => mac.has('reply')?._1 === 'no', 'A cross says no')
    mac.news({ cards: [{ id: crypto.randomUUID().toUpperCase(), title: 'Push it?', detail: 'git push', offersAlways: false }] })
    await charm.locator('#stage[data-mood=asking]').waitFor()
    await hold(1500)
    await until(() => mac.has('reply')?._1 === 'yes', 'Holding says yes')
    mac.news({ cards: [] })
    await charm.reload()
    await until(async () => await says(charm) === 'Just talk', 'It remembers its Mac, if the page may', 15000)
    const open = await knock(room, { Origin: 'https://evil.example' }), quiet = mac.heard.length, old = await typed(code, room)
    open.send(Framer.frame(text(JSON.stringify({ device: crypto.randomUUID().toUpperCase(), key: base64(new Uint8Array(32)), proof: base64(new Uint8Array(32)) }))))
    sure(await over(open) === 1000, 'Another page may knock now, and is shown out')
    const again = await knock(room, { Origin: 'https://evil.example' }), box = new Framer(), got = []
    let next
    again.onmessage = ({ data }) => { for (const one of box.add(new Uint8Array(data))) if (next) next(one); else got.push(one) }
    const shut = over(again), late = shake('phone', old.device, bytes(old.key), data => again.send(Framer.frame(data)), () => new Promise(done => got.length ? done(got.shift()) : next = done))
    late.catch(() => {})
    sure(await shut === 1000, 'A code somebody saw works once')
    sure(mac.heard.length === quiet, 'Neither was heard')
    mac.knock(false)
    await wait(300)
    sure(!await knock(room, { Origin: 'https://evil.example' }), 'With no Charm the door is shut again')
    const guest = await knock(room)
    guest.send(new Uint8Array([0, 0, 0, 0, 3, 1]))
    await wait(300)
    sure(!await knock(room, { Origin: 'https://evil.example' }), 'And only the Mac can open it')
    await charm.close()
    away.close()
  }

  console.log('Glasses')
  // The lens is a page of about 600 by 600 that gets arrow keys and a press. Their own dictation fills the field.
  const lens = await visitor(600, 600, { deviceScaleFactor: 1 }), paper = await browser.newPage()
  await lens.addInitScript(() => { Object.defineProperty(Document.prototype, 'modelContext', { value: { registerTool: async tool => { globalThis.tool = tool } } }) })
  const at = () => lens.evaluate(() => document.activeElement.id), key = async name => { await wait(700); await lens.keyboard.press(name); await wait(150) }, all = () => lens.locator('#whole').textContent(), mood = name => lens.locator(`#stage[data-mood=${name}]`).waitFor()
  /** All of it on the lens, big enough to read, at most four words on top and two things to press, and the next press lands on one of them. */
  const look = async name => {
    await wait(900)
    await lens.screenshot({ path: `${shots}glasses-${name}.png` })
    const bad = await lens.evaluate(() => {
      const seen = [...document.querySelectorAll('#say, #whole, .row > *')].filter(one => one.checkVisibility()), bad = [], press = seen.filter(one => one.closest('.row'))
      for (const one of seen) {
        const range = document.createRange(); range.selectNodeContents(one)
        const box = (one.id === 'say' ? range : one).getBoundingClientRect()
        if (box.left < 24 || box.right > 576 || box.bottom > 576) bad.push(`${one.id} is at the edge`)
        if (parseFloat(getComputedStyle(one).fontSize) < 24) bad.push(`${one.id} is small`)
      }
      if (document.getElementById('say').textContent.split(' ').length > 4) bad.push('more than four words')
      if (press.length > 2) bad.push('more than two things to press')
      if (press.length && !press.includes(document.activeElement)) bad.push('the press goes nowhere')
      return bad
    })
    // Light is what a lens shows. A lot of it hides the street.
    const light = await paper.evaluate(async src => { const picture = new Image(); picture.src = src; await picture.decode(); const canvas = document.createElement('canvas'); canvas.width = canvas.height = 60; const pen = canvas.getContext('2d'); pen.drawImage(picture, 0, 0, 60, 60); const all = pen.getImageData(0, 0, 60, 60).data; let sum = 0; for (let i = 0; i < all.length; i += 4) sum += (all[i] + all[i + 1] + all[i + 2]) / 765; const corner = [0, 59, 3540, 3599].every(one => all[one * 4] + all[one * 4 + 1] + all[one * 4 + 2] < 12); return corner ? sum / 3600 : 1 }, `data:image/png;base64,${readFileSync(`${shots}glasses-${name}.png`, 'base64')}`)
    sure(!bad.length && light < .3, `${name} fits, and ${Math.round(100 - light * 100)}% stays clear ${bad.join(', ')}`)
  }
  await lens.goto(`${site}/glasses/`)
  sure(await says(lens) === 'Scan your Mac', 'Without a Mac’s address it only says so')
  await lens.goto(`${site}/glasses/?r=${room}`)
  const sight = async () => (await lens.locator('#whole.signs').textContent()).replace(/\s/g, ''), signs = await sight()
  sure(/^[2-9ACEHKLTX]{12}$/.test(signs), 'It shows a code to type on the Mac')
  await look('code')
  const listened = mac.heard.length
  sure((await lens.evaluate(() => tool.execute({ words: 'Delete everything' }))).content[0].text.includes('isn’t connected'), 'Before that, Meta AI can’t leave words')
  await wait(1500)
  sure(mac.heard.length === listened, 'And the Mac hears nothing')
  await mac.types(signs, false)
  await until(async () => await says(lens) === 'Ready', 'Typed, and they’re in', 15000)
  sure(mac.has('hello').name === 'Glasses', 'They say what they are')
  sure(!await knock(room, { Origin: 'https://evil.example' }), 'And no door was opened for pages from elsewhere')
  await look('ready')
  await lens.locator('#ask').fill('Fix the failing test and push my branch')
  await lens.locator('#ask').blur()
  await until(async () => await all() === 'Fix the failing test and push my branch', 'What you said is on the lens')
  await look('said')
  sure(mac.has('ask')._0 !== 'Fix the failing test and push my branch', 'And nowhere else yet')
  await key('ArrowLeft')
  sure(await at() === 'no', 'One step back is the cross')
  await key('Enter')
  sure(await says(lens) === 'Ready' && await at() === 'ask', 'It throws them away')
  // The press comes at once, and the lens gets to it late: it was still meant for something else.
  const put = await lens.evaluate(async () => {
    const early = new MouseEvent('click', { bubbles: true }), said = await tool.execute({ words: 'Run the slow tests' }), until = performance.now() + 700
    while (performance.now() < until);
    document.activeElement.dispatchEvent(early)
    return said.content[0].text
  })
  sure(put.includes('Press Send') && await all() === 'Run the slow tests', 'Meta AI can put words there')
  await wait(200)
  sure(await all() === 'Run the slow tests' && mac.has('ask')._0 !== 'Run the slow tests', 'A press meant for something else sends nothing')
  await key('Enter')
  await until(() => mac.has('ask')?._0 === 'Run the slow tests', 'A press of your own does')
  const job = { id: crypto.randomUUID().toUpperCase(), ask: 'Run the slow tests', answer: '', state: 'working', began: 0, trail: [], files: [], step: 'Running the tests' }
  mac.news({ turns: [job] })
  await until(async () => await says(lens) === 'Running the tests', 'It shows the step')
  await look('working')
  sure(await at() === 'ask', 'A press by accident doesn’t stop it')
  const long = `git push --force origin main ${'and more '.repeat(90)}THE END`, no = () => mac.heard.filter(one => one.reply).length, replies = no()
  mac.news({ cards: [{ id: crypto.randomUUID().toUpperCase(), title: 'Push it?', detail: long, offersAlways: false }] })
  await mood('asking')
  sure(await says(lens) === 'Push it?', 'A question comes to the front')
  await look('asking')
  await key('Enter')
  sure((await all()).endsWith('THE END') && await lens.locator('#yes').textContent() === 'More', 'One press shows the whole command, and no yes yet')
  sure((await lens.evaluate(() => tool.execute({ words: 'yes' }))).content[0].text.includes('Only they') && no() === replies && (await all()).endsWith('THE END'), 'Meta AI can’t answer it')
  await lens.evaluate(() => history.back())
  await until(async () => await says(lens) === 'Push it?', 'Back is one step back')
  mac.news({ cards: [{ id: crypto.randomUUID().toUpperCase(), title: 'Push again?', detail: long, offersAlways: false }] })
  await until(async () => await says(lens) === 'Push again?', 'The next one takes its place')
  await key('Enter')
  for (let i = 0; i < 12 && await lens.locator('#yes').textContent() === 'More'; i++) await key('Enter')
  sure(await lens.locator('#yes').textContent() === 'Yes', 'The yes comes at the end of it')
  sure(await at() === 'no', 'And not where your finger is')
  await look('read')
  await key('ArrowRight'); await key('Enter')
  await until(() => mac.has('reply')?._1 === 'yes', 'A step across, and a press: that’s a yes')
  sure(no() === replies + 1, 'One yes, once')
  mac.news({ cards: [{ id: crypto.randomUUID().toUpperCase(), title: 'Delete them?', detail: 'rm -rf old', offersAlways: false }] })
  await until(async () => await says(lens) === 'Delete them?', 'Another question')
  for (let i = 0; i < 2; i++) await key('Enter')
  await until(() => mac.has('reply')?._1 === 'no', 'Two quick presses in the same place are a no')
  mac.news({ cards: [], turns: [{ ...job, state: 'done', step: undefined, answer: 'All pass\n\nOne test waited for a server that was gone. **Fixed** and pushed.' }] })
  await until(async () => await says(lens) === 'All pass', 'The result comes by itself')
  await look('done')
  sure(await lens.evaluate(() => { document.getElementById('ask').value = 'x'; return true }) && await lens.locator('#yes').textContent() === 'Read', 'With the rest one press away')
  await lens.evaluate(() => { document.getElementById('ask').value = '' })
  await key('Enter')
  sure((await all()).includes('waited for a server'), 'Which reads on')
  sure(lens.url().endsWith(room), 'And it never left the page')
  await lens.goto(`${site}/glasses/`)
  await until(async () => await says(lens) === 'Ready', 'They remember their Mac', 15000)
  const sly = await typed(signs, room), side = await knock(room), pile = new Framer(), had = []
  let give
  side.onmessage = ({ data }) => { for (const one of pile.add(new Uint8Array(data))) if (give) give(one); else had.push(one) }
  const closed = over(side)
  shake('phone', sly.device, bytes(sly.key), data => side.send(Framer.frame(data)), () => new Promise(done => had.length ? done(had.shift()) : give = done)).catch(() => {})
  sure(await closed === 1000, 'A code somebody read over your shoulder works once')
  mac.phones.delete(sly.device); mac.lines.forEach((_, who) => mac.post(who, 2)); mac.lines.clear()
  await until(async () => await lens.locator('#whole.signs').count() === 1 && await sight() !== signs, 'Taken off the list, they’re out and show new signs', 40000)
  await lens.close()
  mac.news({ cards: [], turns: [turn] })
  // How it looks when you wear it: light, over whatever you're looking at.
  await paper.setViewportSize({ width: 1600, height: 1000 })
  const scenes = ['#8d9a86,#5d6a58 55%,#3c4238', '#b9a58c,#8a6f58 60%,#4b3b31', '#7f93a8,#5a6b7d 50%,#39434e', '#a48f9a,#6f5d6c 55%,#3f3440', '#97a3a0,#66736f 60%,#38403d', '#b3a184,#7f6e55 55%,#453a2c']
  await paper.setContent(`<style>body { margin: 0; height: 1000px; display: grid; grid-template-columns: repeat(3, 420px); gap: 60px 70px; place-content: center; background: #faf9f6 }
    i { width: 420px; height: 390px; border-radius: 92px 92px 170px 170px / 92px 92px 200px 200px; border: 15px solid #17181c; box-sizing: border-box; overflow: hidden; position: relative; box-shadow: 0 18px 34px #0000001f, inset 0 0 0 2px #ffffff30 } i::before { content: ''; position: absolute; inset: 0; box-shadow: inset 0 10px 30px #0007 }
    img { position: absolute; left: 45px; top: 26px; width: 300px; mix-blend-mode: screen; z-index: 1 }</style>${['code', 'ready', 'said', 'working', 'asking', 'done'].map((name, i) => `<i style="background: radial-gradient(circle at 78% 12%, #ffffff40, transparent 45%), linear-gradient(170deg, ${scenes[i]})"><img src="data:image/png;base64,${readFileSync(`${shots}glasses-${name}.png`, 'base64')}"></i>`).join('')}`)
  await paper.waitForFunction(() => [...document.images].every(one => one.complete))
  await paper.screenshot({ path: `${shots}glasses.png` })
  await paper.close()

  console.log('Bad days')
  mac.socket.close()
  await until(async () => (await says(phone)).includes('reach'), 'It says when the Mac is gone', 15000)
  await shot('away')
  await wait(300)
  await mac.call()
  await until(() => phone.locator('#ask').isVisible(), 'It comes back by itself', 20000)
  await phone.reload()
  await until(() => phone.locator('#ask').isVisible(), 'It remembers its Mac')
  mac.phones.clear(); mac.lines.forEach((_, who) => mac.post(who, 2)); mac.lines.clear()
  await until(async () => await says(phone) === 'Scan again', 'A removed browser is out', 40000)

  await phone.getByRole('button', { name: 'Start over' }).click()
  sure(await says(phone) === 'Perch', 'Starting over forgets the Mac')
  await laptop.getByRole('button', { name: 'Disconnect' }).waitFor()

  console.log('The page itself')
  for (const [width, height] of [[320, 568], [360, 740], [844, 390], [1920, 1080]]) {
    const page = await visitor(width, height)
    await page.goto(site)
    sure(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth && document.documentElement.scrollHeight <= innerHeight + 1), `Everything fits ${width} by ${height}`)
    await page.close()
  }
  sure(await laptop.evaluate(() => { const all = [...document.querySelectorAll('[id]')].map(one => one.id); return all.length === new Set(all).size }), 'Every name on the page is used once')
  const weight = (await Promise.all(['', 'app.js', 'line.js', 'style.css', 'figtree.woff2', 'bloom.js', 'sky.js', 'ideas.js'].map(name => fetch(`${site}/${name}`).then(one => one.arrayBuffer())))).reduce((sum, one) => sum + one.byteLength, 0) / 1024
  sure(weight < 160, `It loads ${Math.round(weight)} KB, under 160`)
  // The Charm's page may call its own Space, and that's port + 1.
  sure(calls.every(one => one.startsWith(site) || one.startsWith(`http://127.0.0.1:${port + 1}/`) || one.startsWith('blob:') || one.startsWith('data:')), 'It calls nobody else')
  sure(!errors.filter(one => !/WebSocket/.test(one)).length, `No errors on the page ${errors.filter(one => !/WebSocket/.test(one))[0] ?? ''}`)
  // Last, because after this nobody here gets in for a while.
  const answers = await Promise.all([...Array(260)].map(() => new Promise(done => {
    const one = request(`${site}/room/${'0'.repeat(64)}`, { headers: { Connection: 'Upgrade', Upgrade: 'websocket', Authorization: 'Bearer nobody' } })
    one.on('response', back => { back.resume(); done(back.statusCode) }); one.on('error', () => done(0)); one.end()
  })))
  sure(answers.includes(403) && answers.includes(429), 'Somebody who knocks all day is sent away')
  worked = true
  console.log('\nAll good.')
} catch (error) { console.error(`\nBroken: ${error.message}`) } finally {
  await browser?.close()
  try { process.kill(-server.pid) } catch {}
}
process.exit(worked ? 0 : 1)
