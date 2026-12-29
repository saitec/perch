// SPDX-License-Identifier: GPL-3.0-or-later
//
//  Puts Perch on an ESP32: installs it if it isn't there yet, tells it your
//  Wi-Fi and hands it your Mac's invitation. All of it goes over the cable. The
//  invitation came from your Mac behind the #, and leaves the address right away.

import { ESPLoader, Transport } from './esptool.js'
import { grow } from '../try/bloom.js'
import { sky } from '../try/sky.js'

const $ = id => document.getElementById(id), wait = time => new Promise(done => setTimeout(done, time))
const facts = new URLSearchParams(location.hash.slice(1).replaceAll('+', '%2B'))
history.replaceState(null, '', location.pathname)
const invite = facts.get('k') && facts.get('d') && facts.get('r') && facts.get('s') ? { s: facts.get('s'), r: facts.get('r'), d: facts.get('d'), k: facts.get('k'), m: facts.get('m') ?? 'Mac' } : null
let link = location.href
if (invite) link += `#${facts}`

const mood = { loud: 0, works: false, asks: false }
grow($('bloom'), () => mood)
sky($('sky'), () => mood)

/** One screen: four words at most, and what you can press. Resolves with what was pressed. */
function show(say, { more = '', choices = [], works = false, far, secret = false } = {}) {
  $('say').textContent = say
  $('more').textContent = more
  mood.works = works
  $('far').hidden = far === undefined
  if (far !== undefined) $('far').value = far
  $('word').hidden = !secret
  return new Promise(done => {
    $('choices').replaceChildren(...choices.map((choice, at) => {
      const button = document.createElement('button')
      button.type = 'button'
      button.className = at ? 'pill' : 'pill solid'
      button.textContent = choice
      button.onclick = () => done(choice)
      return button
    }))
    $('word').onsubmit = event => { event.preventDefault(); done(choices[0]) }
    if (secret) { $('secret').value = ''; $('secret').focus() } else $('choices').firstChild?.focus({ preventScroll: true })
  })
}

/** The cable, once Perch runs at the other end. */
class Cable {
  heard = []
  constructor(port) { this.port = port }
  async open() {
    await this.port.open({ baudRate: 115200, bufferSize: 4096 })
    // Neither of these: together they would hold it in its sleep.
    await this.port.setSignals({ dataTerminalReady: false, requestToSend: false }).catch(() => {})
    this.reader = this.port.readable.getReader()
    this.reading = (async () => {
      const words = new TextDecoder(); let rest = ''
      try {
        for (;;) {
          const { value, done } = await this.reader.read()
          if (done) return
          const lines = (rest + words.decode(value, { stream: true })).split('\n')
          rest = lines.pop().slice(-8000)
          for (const line of lines) if (line.startsWith('perch ')) try { this.heard.push(JSON.parse(line.slice(6))) } catch {}
        }
      } catch { this.isGone = true }
    })()
  }
  async tell(words) {
    const data = new TextEncoder().encode(`\nperch ${JSON.stringify(words)}\n`), writer = this.port.writable.getWriter()
    // In small pieces. It has little room, and other things to do.
    try { for (let at = 0; at < data.length; at += 60) { await writer.write(data.slice(at, at + 60)); await wait(6) } } finally { writer.releaseLock() }
  }
  async hear(name, time) { for (const end = Date.now() + time; Date.now() < end; await wait(40)) { const at = this.heard.findIndex(one => name in one); if (at >= 0) return this.heard.splice(at, 1)[0][name]; if (this.isGone) return } }
  async ask(words, name, time = 6000) { this.heard = this.heard.filter(one => !(name in one)); await this.tell(words); return this.hear(name, time) }
  async close() { await this.reader?.cancel().catch(() => {}); await this.reading; this.reader?.releaseLock(); await this.port.close().catch(() => {}) }
}
/** Perch at the other end of the cable, or nothing. After a restart some boards are gone for a moment, and come back as a new one. */
async function reach(port, time) {
  const same = port.getInfo?.() ?? {}
  for (const end = Date.now() + time; Date.now() < end; await wait(400)) {
    const all = [port, ...(await navigator.serial.getPorts()).filter(one => one !== port && one.getInfo?.().usbVendorId === same.usbVendorId)]
    for (const one of all) {
      const cable = new Cable(one)
      try { await cable.open() } catch { continue }
      // It introduces itself when it starts. If it was awake already, it answers.
      const who = await cable.hear('who', 1800) ?? await cable.ask({ what: 'who' }, 'who', 1500).catch(() => {}) ?? (time > 5000 ? await cable.hear('who', 4000) : undefined)
      if (who) return { cable, who }
      await cable.close().catch(() => {})
    }
  }
}

const manifest = fetch('firmware/manifest.json').then(one => one.ok ? one.json() : null, () => null)
async function piece({ file, sha, at }) {
  const data = await (await fetch(`firmware/${file}`)).arrayBuffer(), sum = [...new Uint8Array(await crypto.subtle.digest('SHA-256', data))].map(one => one.toString(16).padStart(2, '0')).join('')
  if (sum !== sha) throw new Error('The download broke')
  return { address: at, data: new Uint8Array(data) }
}
/** Writes three pieces and leaves the rest alone, so what it knew before stays. */
async function install(port, isCareful) {
  const transport = new Transport(port), quiet = { clean() {}, write() {}, writeLine() {} }
  try {
    const loader = new ESPLoader({ transport, baudrate: isCareful ? 115200 : 460800, terminal: quiet })
    // The careful way uses only what's in the chip itself. The C6 can't write that way with this tool, so it's only slower there.
    const helper = loader.runStub.bind(loader)
    if (isCareful) loader.runStub = async () => {
      if (loader.chip.CHIP_NAME === 'ESP32-C6') return helper()
      loader.FLASH_WRITE_SIZE = 0x400
      await loader.checkCommand('attach its flash', loader.ESP_SPI_ATTACH, new Uint8Array(8))
      return loader.chip
    }
    await loader.main()
    const chip = (await manifest)?.chips[loader.chip.CHIP_NAME]
    if (!chip) return `Not for ${loader.chip.CHIP_NAME}`
    const size = await loader.detectFlashSize().catch(() => undefined)
    if (/^(256|512)KB$|^[12]MB$/.test(size ?? '')) return 'Too small, sorry'
    const fileArray = await Promise.all(chip.files.map(piece)), all = fileArray.reduce((sum, one) => sum + one.data.length, 0)
    const before = fileArray.map((_, at) => fileArray.slice(0, at).reduce((sum, one) => sum + one.data.length, 0))
    show('Putting Perch on it', { works: true, far: 0 })
    await loader.writeFlash({ fileArray, flashMode: 'keep', flashFreq: 'keep', flashSize: 'keep', eraseAll: false, compress: true, reportProgress: (at, written, total) => { $('far').value = (before[at] + written / total * fileArray[at].data.length) / all * 100 } })
    await loader.after('hard_reset')
  } finally { await transport.disconnect().catch(() => {}) }
}

/** The whole way, from a cable to a Mac. */
async function connect() {
  let port
  try { port = await navigator.serial.requestPort() } catch { return }
  show('Looking', { works: true })
  const ours = await manifest
  if (!ours) return 'Can’t download it'
  let found = await reach(port, 1000)
  if (found?.who.version !== ours.version) {
    await found?.cable.close()
    let trouble
    // Some cables can't go fast, and some boards don't like the helper that makes it fast.
    try { trouble = await install(port, false) } catch (error) { console.warn(error); try { trouble = await install(port, true) } catch (error) { console.warn(error); return 'Hold BOOT, try again' } }
    if (trouble) return trouble
    show('Waking it up', { works: true })
    found = await reach(port, 25000)
    if (!found) return 'Press reset, try again'
  }
  let { cable, who } = found
  // The S3 comes with all kinds of screens. M5Stack's are found, these are asked for.
  if (who.chip === 'esp32s3' && !who.wide && !who.is && who.board === 'ESP32') {
    const names = { 'Another one': '', 'Waveshare 1.75': 'waveshare', 'Waveshare 1.75C': 'waveshare-c', 'CrowPanel 1.28': 'crowpanel' }
    const which = names[await show('Which one?', { choices: Object.keys(names) })]
    if (which) {
      show('Waking it up', { works: true })
      await cable.ask({ what: 'board', is: which }, 'board')
      await cable.close()
      found = await reach(port, 25000)
      if (!found) return 'Press reset, try again'
      ;({ cable, who } = found)
    }
  }
  try {
    // It may know its Wi-Fi already, and be on its way there.
    for (const end = Date.now() + 8000; who.network && !who.wifi && Date.now() < end; await wait(500)) who = await cable.ask({ what: 'who' }, 'who') ?? who
    while (!who.wifi) {
      show('Looking for Wi-Fi', { works: true })
      const all = (await cable.ask({ what: 'networks' }, 'networks', 20000) ?? []).slice(0, 6), pick = await show('Which Wi-Fi?', { more: all.length ? '' : 'None here that it can use. It needs 2.4 GHz.', choices: [...all.map(one => one.name), 'Look again'] })
      const chosen = all.find(one => one.name === pick)
      if (!chosen) continue
      if (chosen.locked && await show('Its password', { secret: true, choices: ['Join', 'Back'] }) === 'Back') continue
      const password = chosen.locked ? $('secret').value : ''
      $('secret').value = ''
      show('Joining', { works: true })
      if (await cable.ask({ what: 'join', name: chosen.name, password }, 'joined', 25000)) break
      await show('That didn’t work', { choices: ['Try again'] })
    }
    show('Meeting your Mac', { works: true })
    if (!await cable.ask({ what: 'pair', home: invite }, 'paired')) return 'Start again on Mac'
    for (const end = Date.now() + 40000; Date.now() < end; await wait(700)) {
      const { mac } = await cable.ask({ what: 'who' }, 'who') ?? {}
      if (mac === 'on') { show(who.wide ? 'Hold it and talk' : 'Hold BOOT and talk', { more: 'You can unplug it now, if it has a battery.' }); return true }
      if (mac === 'refused') return 'Start again on Mac'
    }
    return 'Is your Mac awake?'
  } finally { await cable.close() }
}

if (!navigator.serial) {
  const press = await show('Open this in Chrome', { more: 'Or Edge. This browser can’t talk to a cable.', choices: ['Copy the link'] })
  if (press) { await navigator.clipboard.writeText(link); show('Paste it in Chrome') }
} else if (!invite) {
  show('Start on your Mac', { more: 'In Perch: Settings, Devices, ESP32.' })
  const get = Object.assign(document.createElement('a'), { className: 'pill solid', href: 'https://github.com/saitec/perch/releases/latest/download/Perch.dmg', textContent: 'Get Perch' })
  $('choices').append(get)
} else for (let words = 'Plug it in', button = 'Connect'; ;) {
  await show(words, { choices: [button] })
  const went = await connect().catch(error => { console.warn(error); return 'Unplugged? Try again' })
  if (went === true) break
  if (went) (words = went, button = 'Again')
}
