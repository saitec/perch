// SPDX-License-Identifier: GPL-3.0-or-later
//
//  Makes the film, one picture at a time, so it comes out the same on any
//  computer. The Mac's parts come from `./build.sh film build/film/mac`.
//    node Site/film/shoot.mjs phone    the web app with a pretend Mac
//    node Site/film/shoot.mjs film     everything together, then docs/film
//    node Site/film/shoot.mjs stills   the three pictures of the Mac

import { createServer } from 'node:http'
import { mkdirSync, readFileSync, writeFileSync, rmSync } from 'node:fs'
import { spawnSync } from 'node:child_process'
import { createRequire } from 'node:module'

const { chromium } = createRequire(import.meta.url)('playwright')
const root = new URL('../..', import.meta.url).pathname, times = `${root}Site/film/times.json`, T = JSON.parse(readFileSync(times)), FPS = 30
const kinds = { html: 'text/html', js: 'text/javascript', css: 'text/css', json: 'application/json', png: 'image/png', jpg: 'image/jpeg', woff2: 'font/woff2' }
const server = createServer((ask, answer) => { try { const file = readFileSync(root + decodeURI(new URL(ask.url, 'http://x').pathname.slice(1))); answer.setHeader('Content-Type', kinds[ask.url.split('?')[0].split('.').pop()] ?? 'application/octet-stream'); answer.end(file) } catch { answer.statusCode = 404; answer.end() } })
await new Promise(done => server.listen(0, '127.0.0.1', done))
const site = `http://127.0.0.1:${server.address().port}`, browser = await chromium.launch(), number = (at, wide) => String(at).padStart(wide, '0')

// The page's own timers stand still, so this waits out here.
const ready = async page => { for (let i = 0; i < 300; i++) { if (await page.evaluate(() => window.isReady)) return; await new Promise(done => setTimeout(done, 200)) } throw new Error('The stage never got ready') }

if (process.argv[2] === 'phone') {
  const out = `${root}build/film/phone/`
  rmSync(out, { recursive: true, force: true }); mkdirSync(out, { recursive: true })
  const page = await browser.newPage({ viewport: { width: 393, height: 852 }, deviceScaleFactor: 2, hasTouch: true })
  await page.clock.install({ time: new Date('2026-12-26T09:41:00') })
  await page.goto(`${site}/build/site/try/index.html`)
  await page.clock.pauseAt(new Date('2026-12-26T09:41:04'))
  const words = 'Put today’s screenshots in one PDF and send it to Ada', field = page.locator('#words'), first = T.phone + .9, last = T.sent - .5
  let typed = 0, sent = false, yes = false, tidied = false
  const spot = async one => { const box = await one.boundingBox(); return { x: box.x + box.width / 2, y: box.y + box.height / 2 } }
  for (let at = 0; at < T.phoneFrames; at++) {
    const t = T.phone + at / FPS, due = Math.max(0, Math.min(words.length, Math.floor((t - first) / (last - first) * words.length)))
    if (due > typed) { typed = due; await field.fill(words.slice(0, typed)); await field.evaluate(it => { it.scrollLeft = it.scrollWidth }) }
    if (!sent && t >= T.sent) { sent = true; const send = page.locator('#send'); Object.assign(T.taps[0], await spot(send)); await send.click() }
    if (!yes && t >= T.yes) { yes = true; const one = page.getByRole('button', { name: 'Yes' }); Object.assign(T.taps[1], await spot(one)); await one.click() }
    if (!tidied && t >= T.tidy) { tidied = true; const one = page.locator('#chips').getByRole('button', { name: 'Close' }); Object.assign(T.taps[2], await spot(one)); await one.click() }
    await page.clock.runFor(1000 / FPS)
    // CSS has a clock of its own, so it's moved by hand.
    await page.evaluate(step => { for (const one of document.getAnimations()) { one.pause(); one.seen = (one.seen ?? 0) + step; one.currentTime = one.seen } }, 1000 / FPS)
    await page.screenshot({ path: `${out}${number(at, 4)}.jpg`, type: 'jpeg', quality: 92 })
  }
  writeFileSync(times, JSON.stringify(T, null, 1) + '\n')
} else if (process.argv[2] === 'stills') {
  const page = await browser.newPage({ viewport: { width: 1920, height: 1080 }, deviceScaleFactor: 1.25 })
  await page.goto(`${site}/Site/film/stage.html`)
  await ready(page)
  // Playwright's own look at an element waits for a clock that stands still here.
  await page.addStyleTag({ content: '#finger { display: none } #screen { border-radius: 0 }' })
  for (const [name, t] of [['working', T.runs + 4], ['asking', T.asks + 1.5], ['done', T.done + 2.2]]) {
    await page.evaluate(t => window.moment(t), t)
    await page.screenshot({ clip: { x: 78, y: 230, width: 1278, height: 798 }, path: `${root}docs/pictures/still-${name}.jpg`, type: 'jpeg', quality: 88 })
  }
} else {
  const out = `${root}build/film/all/`, count = Math.round(T.over * FPS), only = process.argv.slice(3).map(Number)
  mkdirSync(out, { recursive: true })
  // Each hand takes its own part in its own browser, and warms up first so the sky moves on smoothly.
  const hands = only.length ? 1 : 4, part = Math.ceil(count / hands)
  await Promise.all(Array.from({ length: hands }, async (_, hand) => {
    const own = await chromium.launch(), page = await own.newPage({ viewport: { width: 1920, height: 1080 } })
    page.on('pageerror', error => { console.error(error.message); process.exitCode = 1 })
    await page.goto(`${site}/Site/film/stage.html`)
    await ready(page)
    const frames = only.length ? only.map(t => Math.round(t * FPS)) : Array.from({ length: Math.min(part, count - hand * part) }, (_, at) => hand * part + at)
    for (const [i, at] of frames.entries()) {
      if (i === 0 || only.length) for (let before = 75; before > 0; before--) await page.evaluate(t => window.moment(t), Math.max(0, at - before) / FPS)
      await page.evaluate(t => window.moment(t), at / FPS)
      await page.screenshot({ path: `${out}${only.length ? 'look-' : ''}${number(at, 4)}.jpg`, type: 'jpeg', quality: 95 })
    }
    await own.close()
  }))
  if (!only.length) {
    const run = (...words) => { const one = spawnSync('ffmpeg', ['-y', '-loglevel', 'error', ...words], { stdio: 'inherit' }); if (one.status) process.exit(1) }
    // The very first one is drawn before the sky is.
    const frames = ['-framerate', FPS, '-start_number', '1', '-i', `${out}%04d.jpg`]
    run(...frames, '-c:v', 'libx264', '-crf', '20', '-preset', 'slow', '-pix_fmt', 'yuv420p', '-movflags', '+faststart', `${root}docs/film/perch.mp4`)
    run(...frames, '-c:v', 'libvpx-vp9', '-crf', '33', '-b:v', '0', '-row-mt', '1', '-cpu-used', '3', '-pix_fmt', 'yuv420p', `${root}docs/film/perch.webm`)
    // Whole frames: libwebp_anim patches the last one, and that shows on a soft sky.
    run(...frames, '-vf', 'fps=15,scale=960:-1:flags=lanczos', '-c:v', 'libwebp', '-quality', '62', '-loop', '0', `${root}docs/film/perch.webp`)
    run('-i', `${out}${number(Math.round((T.asks + 1.2) * FPS), 4)}.jpg`, '-q:v', '3', `${root}docs/film/poster.jpg`)
  }
}
await browser.close()
server.close()
