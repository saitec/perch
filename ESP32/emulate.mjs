// SPDX-License-Identifier: GPL-3.0-or-later
//
//  Boots the real firmware in Espressif's emulator and uses it: set up over the
//  cable like the setup page does, then a pretend Mac through the real relay.
//  `node ESP32/emulate.mjs <qemu-system-xtensa>`, after `pio run -e emulator`.

import { spawn } from 'node:child_process'
import { readFileSync, writeFileSync } from 'node:fs'
import { createServer, connect } from 'node:net'
import { Mac } from '../Web/mac.js'

const root = new URL('..', import.meta.url).pathname, built = `${root}ESP32/.pio/build/emulator/`, port = 8794, site = `http://127.0.0.1:${port}`
const wait = time => new Promise(done => setTimeout(done, time)), began = Date.now()
const sure = (fact, words) => { if (!fact) throw new Error(words); console.log('  ✓', words) }
async function until(test, words, time = 45000) { for (const end = Date.now() + time; Date.now() < end; await wait(50)) if (await test()) return console.log('  ✓', words); throw new Error(words) }

// The same three pieces at the same places as the setup page writes them.
const flash = Buffer.alloc(4 << 20, 255)
readFileSync(`${built}bootloader.bin`).copy(flash, 0x1000)
readFileSync(`${built}partitions.bin`).copy(flash, 0x8000)
readFileSync(`${built}firmware.bin`).copy(flash, 0x10000)
const image = `${root}build/esp32/flash.bin`
writeFileSync(image, flash)

const server = spawn('npx', ['wrangler', 'dev', '--persist-to', `${root}build/esp32/relay-${port}`, '--port', port, '--ip', '127.0.0.1', '--show-interactive-dev-session=false', '--log-level=error'], { cwd: `${root}Web`, detached: true, stdio: 'ignore', env: { ...process.env, CI: '1', WRANGLER_SEND_METRICS: 'false' } })
let cable, air, log = '', answers = [], emulator, worked = false
const listen = met => new Promise(done => { const one = createServer(met).listen(0, '127.0.0.1', () => done(one.address().port)) })
const first = await listen(line => { cable = line; let rest = ''; line.on('error', () => {}); line.on('data', data => { log += data; const all = (rest + data).split('\n'); rest = all.pop(); for (const one of all) if (one.startsWith('perch ')) answers.push(JSON.parse(one.slice(6))) }) })
// Its second serial port stands in for Wi-Fi: 1 call, 2 bytes, 3 hang up.
const second = await listen(line => {
  let rest = Buffer.alloc(0), isCut = false
  air = { cut(yes) { isCut = yes; if (yes) this.line?.destroy() } }
  const post = (kind, data = Buffer.alloc(0)) => { for (let at = 0; at === 0 || at < data.length; at += 200) { const part = data.subarray(at, at + 200); line.write(Buffer.concat([Buffer.from([kind, part.length >> 8, part.length & 255]), part])) } }
  line.on('error', () => {})
  line.on('data', data => {
    rest = Buffer.concat([rest, data])
    while (rest.length) {
      if (rest[0] === 1) { rest = rest.subarray(1); air.line?.destroy(); const mine = air.line = connect(port, '127.0.0.1'); mine.on('data', got => air.line === mine && post(2, got)); mine.on('close', () => { if (air.line === mine) { air.line = null; post(3) } }); mine.on('error', () => {}); if (isCut) mine.destroy() } else if (rest[0] === 3) { rest = rest.subarray(1); const old = air.line; air.line = null; old?.destroy() } else if (rest[0] === 2) {
        if (rest.length < 3) return
        const long = rest.readUInt16BE(1)
        if (rest.length < 3 + long) return
        air.line?.write(rest.subarray(3, 3 + long))
        rest = rest.subarray(3 + long)
      } else rest = rest.subarray(1)
    }
  })
})
// In small pieces, at the speed of a real cable. The emulator would pour it all in at once.
let writing = Promise.resolve()
const tell = words => { const all = `perch ${JSON.stringify(words)}\n`; writing = writing.then(async () => { for (let at = 0; at < all.length; at += 60) { cable?.write(all.slice(at, at + 60)); await wait(6) } }) }
async function ask(words, name, time = 20000) { answers = answers.filter(one => !(name in one)); tell(words); for (const end = Date.now() + time; Date.now() < end; await wait(20)) { const one = answers.find(one => name in one); if (one) return one[name] } }
const look = async () => await ask({ what: 'look' }, 'look') ?? {}
// It speaks first: an emulated chip that is spoken to while it starts gets very slow.
const boot = async () => { answers = []; emulator = spawn(process.argv[2] ?? 'qemu-system-xtensa', ['-nographic', '-machine', 'esp32', '-m', '4M', '-drive', `file=${image},if=mtd,format=raw`, '-serial', `tcp:127.0.0.1:${first}`, '-serial', `tcp:127.0.0.1:${second}`, '-monitor', 'none', '-global', 'driver=timer.esp32.timg,property=wdt_disable,value=true'], { stdio: ['ignore', 'inherit', 'inherit'] }); await until(() => cable && air, 'The emulator starts'); let who; await until(() => who = answers.find(one => one.who)?.who, 'It introduces itself', 40000); return who }
const hold = async time => { tell({ what: 'finger', down: true }); await wait(time); tell({ what: 'finger', down: false }); await wait(150) }
try {
  await until(() => fetch(site).then(one => one.ok, () => false), 'The relay is up', 60000)
  console.log('Setting up')
  let who = await boot()
  sure(who.chip === 'esp32' && who.mac === 'none', `It says who it is: ${JSON.stringify(who)}`)
  await until(async () => (await look()).say === 'Plug me in', 'It wants its cable')
  const mac = new Mac(site)
  await mac.call()
  const link = new URLSearchParams(new URL(await mac.invite()).hash.slice(1))
  sure(await ask({ what: 'join', name: 'Home', password: 'secret words' }, 'joined'), 'It joins the network')
  sure(await ask({ what: 'pair', home: { s: site, r: link.get('r'), d: link.get('d'), k: link.get('k'), m: 'Studio Mac' } }, 'paired'), 'It takes the invitation')
  await until(async () => (await ask({ what: 'who' }, 'who')).mac === 'on', 'It finds the Mac by itself', 45000)
  sure(!mac.phones.get(link.get('d')).isNew, 'Both sides changed the key')
  sure(!(log.includes(link.get('k')) || log.includes('secret words')), 'No key and no password came back out of the cable')

  console.log('Using it')
  await until(async () => (await look()).say === 'Hold to talk', 'It’s ready')
  tell({ what: 'finger', down: true })
  await until(() => mac.has('listen')?._0 === true, 'Holding starts the Mac’s ear')
  tell({ what: 'finger', down: false })
  await until(() => mac.has('listen')?._0 === false, 'Letting go sends it')
  const card = { id: crypto.randomUUID().toUpperCase(), title: 'Push the branch?', detail: 'git push -u origin fix-login', from: 'Claude', offersAlways: false }
  mac.news({ cards: [card] })
  await until(async () => (await look()).whole?.endsWith('fix-login'), 'The whole question is on its screen')
  await hold(2200)
  await until(() => mac.has('reply')?.card === card.id && mac.has('reply')._1 === 'yes', 'A hold says yes')
  mac.news({ cards: [] })

  console.log('Trouble')
  air.cut(true)
  await until(async () => (await look()).say === 'Looking', 'A cut line is noticed')
  air.cut(false)
  await until(async () => (await look()).say === 'Hold to talk', 'It comes back')
  who = await ask({ what: 'who' }, 'who')
  sure(who.least > 60000 && who.stack > 2000 && who.drawn > 5, `Room to spare: ${who.least} bytes at worst, ${who.stack} of the stack, ${who.drawn} pictures`)
  // Pull the plug. What it knows was written down.
  emulator.kill('SIGKILL')
  await wait(300)
  cable = air = null
  who = await boot()
  sure(who.network === 'Home', 'After a power cut it knows its network')
  await until(async () => (await look()).say === 'Hold to talk', 'And its Mac')
  sure(!/Guru Meditation|abort\(\)|Backtrace/.test(log), 'It never crashed')
  worked = true
  console.log(`\nAll good, in ${Math.round((Date.now() - began) / 1000)} s.`)
} catch (error) { console.error(`\n✗ ${error.message}\n${log.slice(-1500)}`) } finally {
  emulator?.kill('SIGKILL')
  try { process.kill(-server.pid) } catch {}
  process.exit(worked ? 0 : 1)
}
