// SPDX-License-Identifier: GPL-3.0-or-later
//
//  Runs the firmware's own code here: its parts, its pictures, and its line to a
//  pretend Mac through the real relay. `node ESP32/check.mjs`. It needs g++,
//  mbed TLS (libmbedtls-dev) and `npm install` in Web/.

import { execFileSync, spawn } from 'node:child_process'
import { existsSync, mkdirSync, writeFileSync } from 'node:fs'
import { createInterface } from 'node:readline'
import { webcrypto as crypto } from 'node:crypto'
import { Mac } from '../Web/mac.js'

const root = new URL('..', import.meta.url).pathname, here = `${root}ESP32/`, out = `${root}build/esp32/`, port = 8793, site = `http://127.0.0.1:${port}`
const wait = time => new Promise(done => setTimeout(done, time))
const sure = (fact, words) => { if (!fact) throw new Error(words); console.log('  ✓', words) }
async function until(test, words, time = 10000) { for (const end = Date.now() + time; Date.now() < end; await wait(25)) if (await test()) return console.log('  ✓', words); throw new Error(words) }

mkdirSync(`${out}pictures`, { recursive: true })
// The one header the firmware shares with the world: ArduinoJson, the version platformio.ini names.
if (!existsSync(`${out}ArduinoJson.h`)) writeFileSync(`${out}ArduinoJson.h`, new Uint8Array(await (await fetch('https://github.com/bblanchon/ArduinoJson/releases/download/v7.4.2/ArduinoJson-v7.4.2.h')).arrayBuffer()))
const build = (name, more, flags) => new Promise((done, no) => spawn('g++', ['-std=c++17', '-Wall', '-Wextra', '-Werror', ...flags, '-isystem', out, '-Wno-maybe-uninitialized', '-o', `${out}${name}.run`, `${here}check/${name}.cpp`, ...['line', 'link', 'look', ...more].map(one => `${here}src/${one}.cpp`), '-lmbedcrypto'], { stdio: 'inherit' }).on('exit', code => code ? no(new Error(`${name} doesn't build`)) : done()))
const strict = ['-O1', '-g', '-fsanitize=address,undefined', '-fno-sanitize-recover=all']
await Promise.all([build('device', [], strict), build('parts', ['draw'], strict), build('pictures', ['draw'], ['-O2', '-Wno-unused-parameter'])])
execFileSync(`${out}parts.run`, [`${here}src/art.bin`], { stdio: 'inherit' })
execFileSync(`${out}pictures.run`, [`${here}src/art.bin`, `${out}pictures`])

const server = spawn('npx', ['wrangler', 'dev', '--persist-to', `${root}build/esp32/relay-${port}`, '--port', port, '--ip', '127.0.0.1', '--show-interactive-dev-session=false', '--log-level=warn'], { cwd: `${root}Web`, detached: true, stdio: ['ignore', 'inherit', 'inherit'], env: { ...process.env, CI: '1', WRANGLER_SEND_METRICS: 'false' } })
const all = []
let worked = false
/** One device: the firmware, with a finger and a cable to pull. */
function device() {
  const run = spawn(`${out}device.run`, { stdio: ['pipe', 'pipe', 'inherit'] }), one = { run, keys: [], look: {}, end: null, tell: words => run.stdin.write(JSON.stringify(words) + '\n') }
  run.on('exit', (code, by) => { one.end = code ?? by })
  createInterface({ input: run.stdout }).on('line', line => { const words = JSON.parse(line); if ('kept' in words) one.keys.push(words); else one.look = words })
  one.hold = async time => { one.tell({ down: true }); await wait(time); one.tell({ down: false }); await wait(60) }
  all.push(one)
  return one
}
const read = link => { const all = new URLSearchParams(new URL(link).hash.slice(1)); return { s: site, r: all.get('r'), d: all.get('d'), k: all.get('k') } }
try {
  await until(() => fetch(site).then(one => one.ok, () => false), 'The relay is up', 60000)
  console.log('Coming in')
  const mac = new Mac(site), it = device()
  sure(await until(() => it.look.say === 'Plug me in', 'A new one wants its cable') === undefined, 'It calls nobody before that')
  const invite = read(await mac.invite())
  it.tell({ pair: invite })
  await until(() => it.look.say === 'No Mac', 'It says when the Mac is away')
  await mac.call()
  await until(() => it.look.say === 'Hold to talk', 'It finds the Mac')
  sure(!mac.phones.get(invite.d).isNew && it.keys.at(-1).old === 0 && it.keys.at(-1).kept !== invite.k, 'Both sides changed the key, and the first one is gone')
  sure(mac.heard[0].hello.name === 'ESP32', 'It said its name')

  console.log('One order')
  const count = () => mac.heard.length
  it.tell({ down: true })
  await until(() => mac.has('listen')?._0 === true, 'Holding starts the Mac’s ear')
  mac.news({ hearing: 'put today’s screenshots' })
  await until(() => it.look.whole === 'put today’s screenshots', 'It shows what the Mac hears')
  it.tell({ down: false })
  await until(() => mac.has('listen')?._0 === false, 'Letting go sends it')
  const id = crypto.randomUUID().toUpperCase(), turn = { id, ask: 'x', answer: '', state: 'working', step: 'Making the PDF' }
  mac.news({ hearing: undefined, turns: [turn] })
  await until(() => it.look.say === 'Making the PDF', 'It shows the step')
  await it.hold(1100)
  await until(() => mac.has('stop')?._0 === id, 'A hold stops it')

  console.log('A question')
  const ask = detail => { const card = { id: crypto.randomUUID().toUpperCase(), title: 'Push the branch?', detail, from: 'Claude', offersAlways: true }; mac.news({ cards: [card] }); return card.id }
  let card = ask('git push -u origin fix-login')
  await until(() => it.look.whole === 'Push the branch?\ngit push -u origin fix-login', 'Every word of it is there')
  await it.hold(700)
  sure(!mac.has('reply'), 'Half a hold is no answer')
  await it.hold(1500)
  await until(() => mac.has('reply')?.card === card && mac.has('reply')._1 === 'yes', 'A whole hold is a yes, for this one')
  card = ask('rm -rf build')
  await until(() => it.look.whole.endsWith('build'), 'The next one comes')
  await it.hold(100)
  await until(() => mac.has('reply')?.card === card && mac.has('reply')._1 === 'no', 'A tap is a no')
  card = ask('x'.repeat(390))
  await until(() => it.look.say === 'Look at your Mac', 'One that doesn’t fit is for the Mac')
  const before = count()
  await it.hold(1600)
  sure(count() === before, 'And no hold says yes to it')
  mac.news({ cards: [], turns: [{ ...turn, state: 'done', answer: 'Your PDF is ready\n\nIt’s on your desktop.' }] })
  await until(() => it.look.say === 'Your PDF is ready' && it.look.whole === 'It’s on your desktop.', 'The answer, headline first')
  await it.hold(100)
  await until(() => it.look.say === 'Hold to talk', 'A tap sends it away')

  console.log('Trouble')
  it.tell({ cut: true })
  await until(() => it.look.say === 'Looking', 'A cut line is noticed')
  it.tell({ cut: false })
  await until(() => it.look.say === 'Hold to talk', 'It comes back by itself')
  // The same invitation, for somebody who took a photo of it.
  const thief = device()
  thief.tell({ pair: invite })
  await wait(2500)
  sure(thief.look.say !== 'Hold to talk' && it.look.say === 'Hold to talk', 'A link that was used lets nobody else in')
  const liar = device(), wrong = read(await mac.invite())
  liar.tell({ pair: { ...wrong, k: Buffer.from(crypto.getRandomValues(new Uint8Array(32))).toString('base64') } })
  await wait(2500)
  sure(liar.look.say !== 'Hold to talk', 'Nor does a wrong key')
  // A Mac that says far too much, or something that isn't JSON, only loses the line.
  const line = [...mac.lines.values()].find(one => one.say)
  line.say(0, new Uint8Array(60000).fill(65))
  await until(() => it.look.say !== 'Hold to talk', 'Too much at once ends the line')
  await until(() => it.look.say === 'Hold to talk', 'And it comes back')
  mac.phones.delete(invite.d)
  line.tell; for (const [who] of mac.lines) { mac.post(who, 2); mac.lines.delete(who) }
  await until(() => it.look.say === 'Plug me in', 'Removed on the Mac, it asks for its cable', 40000)
  sure(all.every(one => one.end === null), 'Nothing fell over')
  worked = true
  console.log('\nAll good.')
} catch (error) { console.error(`\n✗ ${error.message}`, all.map(one => [one.look, one.end])) } finally {
  for (const one of all) one.run.kill()
  try { process.kill(-server.pid) } catch {}
  process.exit(worked ? 0 : 1)
}
