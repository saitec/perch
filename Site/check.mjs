// SPDX-License-Identifier: GPL-3.0-or-later
//
//  Visits the public page like a person would, from a folder, the way GitHub
//  serves it. `node Site/check.mjs`, after build.mjs. Give it an address and it
//  visits that instead: `node Site/check.mjs https://saitec.github.io/perch/`

import { createServer } from 'node:http'
import { existsSync, mkdirSync, readFileSync, readdirSync, statSync } from 'node:fs'
import { dirname, join, normalize } from 'node:path'
import { createRequire } from 'node:module'

const root = new URL('..', import.meta.url).pathname
let playwright
try { playwright = createRequire(import.meta.url)('playwright') } catch { playwright = createRequire(`${root}Web/`)('playwright') }
let failed = 0
const sure = (right, what) => { console.log(`${right ? '✓' : '✗'} ${what}`); if (!right) failed++ }

// Every link and picture in the guides leads somewhere.
const pages = ['README.md', 'SECURITY.md', 'CONTRIBUTING.md', 'AGENTS.md', ...readdirSync(`${root}docs`).filter(one => one.endsWith('.md')).map(one => `docs/${one}`)], lost = []
const anchors = file => readFileSync(root + file, 'utf8').split('\n').filter(one => /^#+ /.test(one)).map(one => one.replace(/^#+ /, '').toLowerCase().replace(/[^\w\- ]/g, '').replaceAll(' ', '-'))
for (const page of pages) for (const [, a, b] of readFileSync(root + page, 'utf8').matchAll(/\]\(([^)\s]+)\)|(?:src|href)="([^"]+)"/g)) {
  const to = a ?? b
  if (/^(https?:|mailto:)/.test(to)) continue
  const [path, name] = to.split('#'), file = path ? normalize(join(dirname(page), path)) : page
  if (!existsSync(root + file) || (name && file.endsWith('.md') && !anchors(file).includes(name))) lost.push(`${page} → ${to}`)
}
sure(!lost.length, `Every link in the guides leads somewhere ${lost.join(', ')}`)

let at = process.argv[2], server
if (!at) {
  const kinds = { html: 'text/html', js: 'text/javascript', css: 'text/css', png: 'image/png', jpg: 'image/jpeg', woff2: 'font/woff2', mp4: 'video/mp4' }
  server = createServer((ask, answer) => {
    let path = decodeURI(new URL(ask.url, 'http://x').pathname)
    if (path.endsWith('/')) path += 'index.html'
    const file = `${root}build/site/${path.replace(/^\/perch\//, '')}`
    if (!path.startsWith('/perch/') || !existsSync(file) || statSync(file).isDirectory()) { answer.statusCode = 404; return answer.end() }
    answer.setHeader('Content-Type', kinds[file.split('.').pop()] ?? 'application/octet-stream')
    answer.end(readFileSync(file))
  })
  await new Promise(done => server.listen(0, '127.0.0.1', done))
  at = `http://127.0.0.1:${server.address().port}/perch/`
}
const browser = await playwright.chromium.launch(), shots = `${root}build/shots`
mkdirSync(shots, { recursive: true })

async function visit(name, width, height, more = {}) {
  const page = await browser.newPage({ viewport: { width, height }, ...more }), wrong = [], asked = new Set()
  page.on('pageerror', error => wrong.push(error.message))
  page.on('response', one => { if (one.status() >= 400) wrong.push(`${one.status()} ${one.url()}`) })
  page.on('request', one => asked.add(new URL(one.url()).origin))
  await page.goto(at)
  await page.waitForTimeout(500)
  await page.screenshot({ path: `${shots}/${name}-top.png` })
  await page.locator('#try').scrollIntoViewIfNeeded()
  const phone = page.frameLocator('.phone iframe'), says = phone.locator('#say')
  const heard = (words, time = 20000) => says.filter({ hasText: words }).waitFor({ timeout: time }).then(() => true, () => false)
  await phone.locator('#words').waitFor()
  return { page, phone, heard, wrong, asked, name }
}
async function leave({ page, wrong, asked, name }) {
  await page.evaluate(async () => { for (let y = 0; y < document.body.scrollHeight; y += 500) { scrollTo(0, y); await new Promise(done => setTimeout(done, 60)) } })
  sure(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth), `${name}: nothing goes off to the side`)
  sure(await page.evaluate(() => [...document.images].every(one => one.complete && one.naturalWidth)), `${name}: every picture is there`)
  sure(await page.evaluate(() => [...document.querySelectorAll('body *')].every(one => !one.childNodes.length || ![...one.childNodes].some(node => node.nodeType === 3 && node.textContent.trim()) || parseFloat(getComputedStyle(one).fontSize) >= 15)), `${name}: no tiny words`)
  sure(!wrong.length, `${name}: nothing went wrong ${wrong.join(', ')}`)
  sure([...asked].every(one => at.startsWith(one) || one === 'null'), `${name}: it calls nobody else`)
  await page.close()
}

await Promise.all([
  (async () => {
    const one = await visit('laptop', 1440, 900), { page, phone, heard } = one
    await page.locator('.asks button').first().click()
    sure(await heard('Making the PDF'), 'The phone says what the Mac is doing')
    sure(await heard('Send the PDF?'), 'It asks before it sends')
    await page.screenshot({ path: `${shots}/asking.png` })
    await phone.getByRole('button', { name: 'Yes' }).click()
    sure(await heard('Sent to Ada'), 'A yes, and it’s sent')
    await phone.locator('#chips').getByRole('button', { name: 'Delete' }).click()
    await phone.locator('#chips').getByRole('button', { name: 'Undo' }).click()
    sure(await phone.locator('#chips').getByRole('button', { name: 'Delete' }).waitFor().then(() => true, () => false), 'Delete, and undo')
    const film = await page.evaluate(async () => { const one = document.querySelector('video'); one.load(); await new Promise((done, no) => { one.onloadedmetadata = done; one.onerror = () => no(new Error('The film is broken')) }); return one.duration })
    sure(film > 15, `The film is ${Math.round(film)} seconds`)
    // The two you wear, live on the page.
    await page.locator('#wear').scrollIntoViewIfNeeded()
    const lens = page.frameLocator('.lens iframe'), charm = page.frameLocator('.charm iframe')
    await lens.locator('#ask').fill('Find me a hotel')
    await lens.locator('#ask').blur()
    await page.waitForTimeout(600)
    await lens.getByRole('button', { name: 'Send' }).click()
    sure(await lens.locator('#stage[data-mood=working]').waitFor().then(() => true, () => false), 'The lens works on the page')
    sure(await charm.locator('#say').filter({ hasText: 'Just talk' }).waitFor().then(() => true, () => false), 'So does the Charm')
    await page.waitForTimeout(900)
    await page.locator('#wear').screenshot({ path: `${shots}/wear.png` })
    await leave(one)
  })(),
  (async () => {
    const one = await visit('phone', 390, 844, { hasTouch: true, isMobile: true }), { page, phone, heard } = one
    await page.locator('.asks button').nth(2).tap()
    sure(await heard('80'), '16 times 5 is 80')
    await page.locator('.asks button').first().tap()
    await heard('Send the PDF?')
    await phone.getByRole('button', { name: 'No', exact: true }).tap()
    sure(await heard('Left as it was'), 'A no, and nothing is sent')
    await leave(one)
  })(),
  (async () => {
    const one = await visit('small', 360, 640, { reducedMotion: 'reduce' }), { page, phone } = one
    sure(await page.evaluate(() => document.querySelector('video').paused), 'The film waits for people who want less motion')
    await phone.locator('#words').fill('Find me a hotel')
    await phone.locator('#send').click()
    await phone.getByRole('button', { name: 'Stop' }).click()
    await page.waitForTimeout(3500)
    sure(!(await phone.locator('#say').textContent()).includes('Making'), 'Stop stops it')
    await leave(one)
  })(),
])

// MARK: The page that puts Perch on an ESP32
// The board is made of words here. ESP32/setup.mjs has the real firmware on the cable.
if (!process.argv[2]) {
  const open = async (more, hash = '') => {
    const page = await browser.newPage({ viewport: { width: 1280, height: 800 } }), wrong = [], asked = []
    page.on('pageerror', error => wrong.push(error.message))
    page.on('request', one => asked.push(one.url()))
    await page.route('**/firmware/manifest.json', way => way.fulfill({ json: { version: 'new', chips: {} } }))
    if (more) await page.addInitScript(more)
    await page.goto(`${at}esp32/${hash}`)
    return { page, wrong, asked, says: words => page.locator('#say').filter({ hasText: words }).waitFor({ timeout: 15000 }).then(() => true, () => false) }
  }
  const plain = await open(() => Object.defineProperty(navigator, 'serial', { value: { requestPort() {} } }))
  sure(await plain.says('Start on your Mac'), 'The ESP32’s page without an invitation says where to start')
  const other = await open(() => Object.defineProperty(navigator, 'serial', { value: undefined }))
  sure(await other.says('Open this in Chrome'), 'In a browser without cables it says which one to use')
  const key = 'c2VjcmV0c2VjcmV0c2VjcmV0c2VjcmV0c2VjcmV0MTI=', hash = `#d=6E0C0D52-2C1B-4B53-9E62-7B1F7F2C9A10&k=${encodeURIComponent(key)}&m=Studio&p=1&h=&r=${'a'.repeat(64)}&s=${encodeURIComponent('https://perch.example')}`
  const { page, wrong, asked, says } = await open(() => {
    const board = globalThis.board = { is: '', wifi: false, mac: 'none', heard: [], opened: 0 }
    let give
    const say = words => give?.enqueue(new TextEncoder().encode(`noise\nperch ${JSON.stringify(words)}\r\n`))
    const who = () => say({ who: { version: 'new', chip: 'esp32s3', board: 'ESP32', is: board.is, wide: board.is ? 466 : 0, wifi: board.wifi, network: board.wifi ? 'Home' : '', mac: board.mac } })
    const port = {
      getInfo: () => ({ usbVendorId: 1 }), setSignals: async () => {}, async close() { this.readable = this.writable = give = null },
      async open() {
        let rest = ''
        this.readable = new ReadableStream({ start: one => { give = one } })
        this.writable = new WritableStream({ write: data => {
          const lines = (rest + new TextDecoder().decode(data)).split('\n')
          rest = lines.pop()
          for (const line of lines) if (line.startsWith('perch ')) {
            const words = JSON.parse(line.slice(6))
            board.heard.push(words)
            if (words.what === 'who') who()
            if (words.what === 'networks') say({ networks: [{ name: '<img src=x onerror=alert(1)>', strength: -40, locked: true }, { name: 'Home', strength: -50, locked: true }] })
            if (words.what === 'board') { board.is = words.is; say({ board: true }) }
            if (words.what === 'join') { board.wifi = words.password === 'right'; say({ joined: board.wifi }) }
            if (words.what === 'pair') { board.mac = 'looking'; setTimeout(() => { board.mac = 'on' }, 900); say({ paired: true }) }
          }
        } })
        setTimeout(who, 50)
      },
    }
    Object.defineProperty(navigator, 'serial', { value: { requestPort: async () => port, getPorts: async () => [port] } })
  }, hash)
  sure(!page.url().includes('#') && await says('Plug it in'), 'With one, the key leaves the address at once')
  await page.waitForTimeout(700)
  await page.screenshot({ path: `${shots}/esp32-plug.png` })
  await page.getByRole('button', { name: 'Connect' }).click()
  sure(await says('Which one?'), 'It asks which screen an S3 has')
  await page.getByRole('button', { name: 'Waveshare 1.75', exact: true }).click()
  sure(await says('Which Wi-Fi?') && await page.locator('#choices img').count() === 0, 'It lists the networks, and a nasty name stays a name')
  await page.screenshot({ path: `${shots}/esp32-wifi.png` })
  for (const word of ['wrong', 'right']) {
    await page.getByRole('button', { name: 'Home' }).click()
    await page.locator('#secret').fill(word)
    await page.keyboard.press('Enter')
    if (word === 'wrong') { sure(await says('That didn’t work'), 'A wrong password can be tried again'); await page.getByRole('button', { name: 'Try again' }).click() }
  }
  sure(await says('Hold it and talk'), 'And the board is Perch')
  await page.screenshot({ path: `${shots}/esp32-done.png` })
  const heard = await page.evaluate(() => globalThis.board.heard)
  sure(heard.some(one => one.what === 'board' && one.is === 'waveshare') && heard.some(one => one.what === 'pair' && one.home.k === key && one.home.s === 'https://perch.example'), 'It got its screen and its invitation')
  sure(!wrong.length && asked.every(one => one.startsWith(at) && !one.includes('c2Vj')), `The page called nobody else, and told nobody the key ${wrong.join(', ')}`)
}
await browser.close()
server?.close()
console.log(failed ? `${failed} wrong` : 'All good')
process.exit(failed ? 1 : 0)
