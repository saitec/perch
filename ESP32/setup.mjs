// SPDX-License-Identifier: GPL-3.0-or-later
//
//  The one click, for real: a browser on the setup page, a cable that resets the
//  chip like the two wires on a real board do, and Espressif's emulator with an
//  empty chip at the other end. The page has to write Perch on it, tell it the
//  Wi-Fi and introduce it to a Mac. `node ESP32/setup.mjs <qemu-system-xtensa>`,
//  after `node ESP32/build.mjs 7 pio emulator` and `node Site/build.mjs`.

import { spawn } from 'node:child_process'
import { existsSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs'
import { createServer } from 'node:http'
import { createServer as listen, connect } from 'node:net'
import { createRequire } from 'node:module'
import { Mac } from '../Web/mac.js'

const root = new URL('..', import.meta.url).pathname, port = 8795, relay = `http://127.0.0.1:${port}`, { chromium } = createRequire(`${root}Web/`)('playwright')
const wait = time => new Promise(done => setTimeout(done, time)), began = Date.now()
const sure = (fact, words) => { if (!fact) throw new Error(words); console.log('  ✓', words) }
async function until(test, words, time = 20000) { for (const end = Date.now() + time; Date.now() < end; await wait(100)) if (await test()) return console.log('  ✓', words); throw new Error(words) }

mkdirSync(`${root}build/esp32`, { recursive: true })
const image = `${root}build/esp32/empty.bin`, version = JSON.parse(readFileSync(`${root}build/site/esp32/firmware/manifest.json`)).version
writeFileSync(image, Buffer.alloc(4 << 20, 255))

const server = spawn('npx', ['wrangler', 'dev', '--persist-to', `${root}build/esp32/relay-${port}`, '--port', port, '--ip', '127.0.0.1', '--show-interactive-dev-session=false', '--log-level=error'], { cwd: `${root}Web`, detached: true, stdio: 'ignore', env: { ...process.env, CI: '1', WRANGLER_SEND_METRICS: 'false' } })
const kinds = { html: 'text/html', js: 'text/javascript', css: 'text/css', png: 'image/png', woff2: 'font/woff2', json: 'application/json' }
const site = createServer((ask, answer) => {
  const path = new URL(ask.url, 'http://x').pathname, file = `${root}build/site/${path.replace(/^\/perch\//, '')}${path.endsWith('/') ? 'index.html' : ''}`
  if (!existsSync(file)) { answer.statusCode = 404; return answer.end() }
  answer.setHeader('Content-Type', kinds[file.split('.').pop()] ?? 'application/octet-stream')
  answer.end(readFileSync(file))
})
await new Promise(done => site.listen(0, '127.0.0.1', done))
const at = `http://127.0.0.1:${site.address().port}/perch/esp32/`

// MARK: The board at the other end of the cable

let chip, cable, starts = { rom: 0, flash: 0 }, log = '', page
const doors = met => new Promise(done => { const one = listen(met).listen(0, '127.0.0.1', () => done(one.address().port)) })
const first = await doors(line => { cable = line; line.on('error', () => {}); line.on('data', data => { log = (log + data.toString('latin1')).slice(-200000); page?.evaluate(all => globalThis.fromBoard?.(all), data.toString('base64')).catch(() => {}) }) })
const second = await doors(line => {
  let rest = Buffer.alloc(0), far
  const post = (kind, data = Buffer.alloc(0)) => { for (let from = 0; from === 0 || from < data.length; from += 200) { const part = data.subarray(from, from + 200); line.write(Buffer.concat([Buffer.from([kind, part.length >> 8, part.length & 255]), part])) } }
  line.on('error', () => {})
  line.on('close', () => far?.destroy())
  line.on('data', data => {
    rest = Buffer.concat([rest, data])
    while (rest.length) {
      if (rest[0] === 1) { rest = rest.subarray(1); far?.destroy(); const mine = far = connect(port, '127.0.0.1'); mine.on('data', got => far === mine && post(2, got)); mine.on('close', () => { if (far === mine) { far = null; post(3) } }); mine.on('error', () => {}) } else if (rest[0] === 2) {
        if (rest.length < 3 || rest.length < 3 + rest.readUInt16BE(1)) return
        const long = rest.readUInt16BE(1)
        far?.write(rest.subarray(3, 3 + long))
        rest = rest.subarray(3 + long)
      } else { if (rest[0] === 3) { const old = far; far = null; old?.destroy() } rest = rest.subarray(1) }
    }
  })
})
/// Starts it the way its two pins say: from what's written on it, or waiting to be written.
async function start(isWaiting) {
  if (chip) { const gone = new Promise(done => chip.once('exit', done)); chip.kill('SIGKILL'); await gone }
  cable = null
  starts[isWaiting ? 'rom' : 'flash']++
  chip = spawn(process.argv[2] ?? 'qemu-system-xtensa', ['-nographic', '-machine', 'esp32', '-m', '4M', '-drive', `file=${image},if=mtd,format=raw`, '-serial', `tcp:127.0.0.1:${first}`, '-serial', `tcp:127.0.0.1:${second}`, '-monitor', 'none', '-global', 'driver=timer.esp32.timg,property=wdt_disable,value=true', ...(isWaiting ? ['-global', 'driver=esp32.gpio,property=strap_mode,value=0x0f'] : [])], { stdio: ['ignore', 'inherit', 'inherit'] })
  while (!cable) await wait(20)
}
// Two transistors sit between the wires and the chip: only one wire at a time does anything.
let dtr = false, rts = false, isHeld = false
async function wires(one, two) {
  dtr = one; rts = two
  if (rts && !dtr) isHeld = true
  else if (isHeld) { isHeld = false; await start(dtr) }
}

let browser, worked = false
try {
  await until(() => fetch(relay).then(one => one.ok, () => false), 'The relay is up', 60000)
  const mac = new Mac(relay)
  await mac.call()
  const link = new URL(await mac.invite()), key = new URLSearchParams(link.hash.slice(1)).get('k')
  await start(false)
  browser = await chromium.launch()
  page = await browser.newPage({ viewport: { width: 1280, height: 800 }, reducedMotion: 'reduce' })
  const wrong = [], said = []
  page.on('pageerror', error => wrong.push(error.message))
  page.on('console', one => said.push(one.text()))
  await page.exposeFunction('toBoard', all => { cable?.write(Buffer.from(all, 'base64')) })
  await page.exposeFunction('wires', wires)
  // What Chrome gives a page once somebody picked a cable.
  await page.addInitScript(() => {
    let give, dtr = false, rts = false, rest = []
    const port = {
      readable: null, writable: null, getInfo: () => ({ usbVendorId: 0x10c4, usbProductId: 0xea60 }),
      async open() {
        if (this.readable) throw new Error('Open already')
        rest = []
        this.readable = new ReadableStream({ start: one => { give = one }, cancel: () => { give = null } })
        this.writable = new WritableStream({ write: async data => { let all = ''; for (const one of data) all += String.fromCharCode(one); await globalThis.toBoard(btoa(all)) } })
      },
      async close() { if (this.readable?.locked || this.writable?.locked) throw new Error('Still in use'); this.readable = this.writable = give = null },
      async setSignals(all) { dtr = all.dataTerminalReady ?? dtr; rts = all.requestToSend ?? rts; await globalThis.wires(dtr, rts) },
      addEventListener() {}, removeEventListener() {},
    }
    globalThis.fromBoard = all => { try { give?.enqueue(Uint8Array.from(atob(all), one => one.charCodeAt(0))) } catch {} }
    Object.defineProperty(navigator, 'serial', { value: { requestPort: async () => port, getPorts: async () => [port], addEventListener() {}, removeEventListener() {} } })
  })
  const says = async (words, time) => { try { await page.locator('#say').filter({ hasText: words }).waitFor({ timeout: time ?? 20000 }) } catch { throw new Error(`“${words}” never came. It says “${await page.locator('#say').textContent()}”. ${said.join('\n').slice(-1500)}`) } console.log(`  ✓ “${words}”`) }
  await page.goto(`${at}${link.hash}&s=${encodeURIComponent(relay)}`)
  await says('Plug it in')
  sure(!page.url().includes('#') && !(await page.content()).includes(key), 'The key left the address at once')
  await page.getByRole('button', { name: 'Connect' }).click()
  await says('Putting Perch on it', 60000)
  await says('Waking it up', 120000)
  sure(starts.rom >= 1, 'The page put the chip to sleep and wrote it')
  const flash = readFileSync(image), wanted = readFileSync(`${root}ESP32/out/emulator-firmware.bin`)
  sure(flash.subarray(0x10000, 0x10000 + wanted.length).equals(wanted), 'Every byte arrived')
  await says('Which Wi-Fi?', 40000)
  await page.getByRole('button', { name: 'Home' }).click()
  await says('Its password')
  await page.locator('#secret').fill('wrong')
  await page.keyboard.press('Enter')
  await says('That didn’t work')
  await page.getByRole('button', { name: 'Try again' }).click()
  await page.getByRole('button', { name: 'Home' }).click()
  await page.locator('#secret').fill('secret words')
  await page.getByRole('button', { name: 'Join' }).click()
  await says('and talk', 45000)
  sure(!mac.phones.get(new URLSearchParams(link.hash.slice(1)).get('d')).isNew, 'The Mac knows it, with a new key')
  sure(!log.includes(key) && !log.includes('secret words'), 'No key and no password came back out of the cable')

  // Later, with another Mac: it's installed, and it knows the Wi-Fi.
  const again = starts.rom, next = new URL(await mac.invite())
  await page.goto('about:blank')
  await page.goto(`${at}${next.hash}&s=${encodeURIComponent(relay)}`)
  await page.getByRole('button', { name: 'Connect' }).click()
  await says('and talk', 45000)
  sure(starts.rom === again, `Installed already (version ${version}), so it’s only introduced`)
  sure(!wrong.length, `Nothing went wrong ${wrong.join(', ')}`)
  worked = true
  console.log(`\nAll good, in ${Math.round((Date.now() - began) / 1000)} s.`)
} catch (error) { console.error(`\n✗ ${error.message}\n${log.slice(-800)}`) } finally {
  chip?.kill('SIGKILL')
  await browser?.close()
  try { process.kill(-server.pid) } catch {}
  process.exit(worked ? 0 : 1)
}
