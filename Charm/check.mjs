// SPDX-License-Identifier: GPL-3.0-or-later
//
//  Holds the Charm's page the way a person would, with the pretend Mac, in a
//  window as big and as round as a Charm's. Pictures go to build/charm. Coming
//  in, for real and by force, is in Web/check.js. `node Charm/check.mjs`

import { mkdirSync, readFileSync, rmSync } from 'node:fs'
import { createRequire } from 'node:module'

const { chromium } = createRequire(new URL('../Web/check.js', import.meta.url))('playwright')
const root = new URL('..', import.meta.url).pathname, shots = `${root}build/charm/`
rmSync(shots, { recursive: true, force: true })
mkdirSync(shots, { recursive: true })
const wait = time => new Promise(done => setTimeout(done, time)), sure = (fact, words) => { if (!fact) throw new Error(words); console.log('  ✓', words) }
async function until(test, words, time = 15000) { for (const end = Date.now() + time; Date.now() < end; await wait(40)) if (await test()) return console.log('  ✓', words); throw new Error(words) }

setTimeout(() => { console.error('\nBroken: too slow'); process.exit(1) }, 90000).unref()
const browser = await chromium.launch(), errors = [], calls = []
let worked = false
try {
  const page = await (await browser.newContext({ viewport: { width: 480, height: 480 }, deviceScaleFactor: 2, hasTouch: true })).newPage()
  page.setDefaultTimeout(6000)
  page.on('pageerror', error => errors.push(error.message))
  page.on('console', note => note.type() === 'error' && errors.push(note.text()))
  page.on('request', one => calls.push(one.url()))
  await page.addInitScript(() => { globalThis.felt = []; Navigator.prototype.vibrate = how => felt.push(how) })
  await page.goto(`file://${root}Charm/Perch.html`)
  const say = () => page.locator('#say').textContent(), whole = () => page.locator('#whole').textContent(), mood = name => page.locator(`#stage[data-mood=${name}]`).count(), yes = page.locator('#yes'), no = page.locator('#no')
  /** In reach of the corners and the camera, big enough, and never more than two words and two buttons. */
  const fits = async what => {
    const bad = await page.evaluate(() => {
      const isIn = (x, y) => { const a = Math.max(144 - x, x - 336, 0), b = Math.max(144 - y, y - 336, 0); return x >= 0 && y >= 0 && x <= 480 && y <= 480 && Math.hypot(a, b) <= 144 }
      const seen = one => one.checkVisibility({ visibilityProperty: true, opacityProperty: true }), bad = []
      for (const one of [...document.querySelectorAll('#say, #whole, .row button')].filter(seen)) {
        // Words are only as wide as they are.
        const range = document.createRange(); range.selectNodeContents(one)
        const isButton = one.closest('.row'), box = (isButton ? one : range).getBoundingClientRect(), curve = isButton ? box.height * .15 : 0
        if (isButton && Math.min(box.width, box.height) < 64) bad.push(`${one.id} is small`)
        if (box.right > 176 && box.left < 304 && box.top < 64) bad.push(`${one.id} is under the camera`)
        if (one.id !== 'whole') for (const x of [box.left + curve, box.right - curve]) for (const y of [box.top + curve, box.bottom - curve]) if (!isIn(x, y)) bad.push(`${one.id} is in a corner`)
      }
      if (seen(document.getElementById('say')) && document.getElementById('say').textContent.split(' ').length > 2) bad.push('more than two words')
      if ([...document.querySelectorAll('.row button')].filter(seen).length > 2) bad.push('more than two buttons')
      return bad
    })
    sure(!bad.length, `${what} fits ${bad.join(', ')}`)
  }
  const shot = async (name, what) => { await wait(650); await page.screenshot({ path: `${shots}${name}.png` }); await fits(what) }
  const at = async () => { const box = await yes.boundingBox(); await page.mouse.move(box.x + 106, box.y + 42) }
  const hold = async (time = 1600) => { await at(); await page.mouse.down(); await wait(time); await page.mouse.up() }

  console.log('Talking')
  sure(await say() === 'Just talk', 'It opens ready')
  await shot('ready', 'The first look')
  await page.locator('#petals').click()
  await until(async () => await mood('hearing') && (await whole()).split(' ').length > 3, 'Your words appear as you talk')
  await until(() => mood('said'), 'And stay until you decide')
  await shot('said', 'What you said')
  await no.click()
  sure(await say() === 'Just talk', 'A cross throws them away')
  await page.locator('#petals').click()
  await until(() => mood('said'), 'Again')
  await yes.click()
  await wait(900)
  sure(await mood('said'), 'A bump against the bag sends nothing')
  await at(); await page.mouse.down(); await wait(250)
  await page.mouse.move(20, 200); await wait(700); await page.mouse.up()
  sure(await page.locator('#wash').evaluate(one => getComputedStyle(one).clipPath.startsWith('circle(0px')), 'And the gray goes back')
  sure(await mood('said'), 'Nor does a finger that slides off')
  await hold(850)
  await until(() => mood('working'), 'Holding it does')
  await wait(1200)
  await shot('working', 'The work')

  console.log('A question')
  await until(() => mood('asking'), 'It comes to the front')
  await shot('asking', 'The question')
  await page.locator('#say').click()
  sure((await whole()).includes('git push -u origin'), 'A tap shows the whole command')
  await page.locator('#whole').click()
  await at(); await page.mouse.down(); await wait(300)
  sure((await whole()).includes('git push -u origin'), 'And it unfolds as you reach for the yes')
  await page.mouse.up()
  await wait(800)
  sure(await mood('asking'), 'Let go early and nothing happens')
  // Halfway, without racing the clock.
  await page.evaluate(() => { document.getElementById('say').click(); const one = document.getElementById('wash'); one.style.setProperty('--hold', '0s'); one.style.setProperty('--full', .6); one.className = 'grows' })
  await shot('reaching', 'Halfway to a yes')
  await page.evaluate(() => { document.getElementById('wash').className = ''; document.getElementById('wash').style.removeProperty('--full') })
  await wait(300)
  await hold()
  await until(() => mood('done'), 'Hold it, and it goes on')
  await shot('done', 'The result')
  await page.locator('#say').click()
  await shot('read', 'The rest of it')
  await no.click()
  sure(await say() === 'Just talk', 'A cross, and it’s ready again')

  console.log('Saying no')
  await page.locator('#petals').click()
  await until(() => mood('said'), 'Another job')
  // The slowest page there is: it's busy from just before the finger comes until after it left.
  sure(await page.evaluate(() => {
    const one = document.getElementById('yes'), send = (type, at) => { const event = new PointerEvent(type, { bubbles: true }); Object.defineProperty(event, 'timeStamp', { value: at }); one.dispatchEvent(event) }
    const was = document.getElementById('stage').dataset.mood
    send('pointerdown', 1000); send('pointerup', 1400)
    return was === 'said' && document.getElementById('stage').dataset.mood === 'said' && (send('pointerdown', 2000), send('pointerup', 2800), document.getElementById('stage').dataset.mood !== 'said')
  }), 'A busy page still knows how long you held')
  await until(() => mood('working'), 'It works')
  await no.click()
  await until(async () => await say() === 'Stopped', 'A cross stops it')
  sure(await page.evaluate(() => felt.length) > 8, 'You felt all of it')

  // All of them, in something like a Charm: 36 mm of screen in 54 mm of case.
  const sheet = await (await browser.newContext({ viewport: { width: 1600, height: 830 } })).newPage()
  const all = ['ready', 'said', 'working', 'asking', 'reaching', 'done'].map(name => `<i><img src="data:image/png;base64,${readFileSync(`${shots}${name}.png`, 'base64')}"></i>`).join('')
  await sheet.setContent(`<style>body { margin: 0; height: 830px; display: grid; grid-template-columns: repeat(3, 340px); gap: 40px 110px; place-content: center; background: #faf9f6 }
    i { width: 340px; height: 340px; padding: 39px; border-radius: 116px; background: linear-gradient(160deg, #33363f, #0b0c10 45%); box-shadow: inset 0 0 0 2px #ffffff26, 0 14px 26px #0000001f; box-sizing: border-box; position: relative }
    i::after { content: ''; position: absolute; left: 50%; top: 47px; width: 22px; height: 22px; margin-left: -11px; border-radius: 50%; background: radial-gradient(circle, #2b3a66 20%, #0a0b0f 50%); box-shadow: 0 0 0 3px #000 } img { width: 100%; border-radius: 30%; display: block }</style>${all}`)
  await sheet.waitForFunction(() => [...document.images].every(one => one.complete))
  await sheet.screenshot({ path: `${shots}charm.png` })

  console.log('The page itself')
  sure(calls.every(one => /^(file|data|blob):/.test(one)), 'It calls nobody')
  sure(!errors.length, `No errors ${errors[0] ?? ''}`)
  worked = true
  console.log('\nAll good.')
} catch (error) { console.error(`\nBroken: ${error.message}`) } finally { await browser.close() }
process.exit(worked ? 0 : 1)
