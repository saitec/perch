// SPDX-License-Identifier: GPL-3.0-or-later
//
//  Perch on a Muse Charm. You talk. Your words appear. Hold to go, or cross
//  them out. The same two when your Mac asks. There is nothing else to press.
//
//  A page on the Charm gets no microphone, but the Charm's own button does: you
//  tell Muse, and Muse leaves your words here (Charm/server). Where a browser has
//  ears of its own, tapping the petals works too.

import * as line from '../Web/public/line.js'
import * as pretend from '../Site/pretend.js'
import { grow } from '../Web/public/bloom.js'
import { sky } from '../Web/public/sky.js'

const $ = id => document.getElementById(id), stage = $('stage'), HOLD = 700, READ = 1300
const mine = document.querySelector('meta[name=perch]').dataset, isDemo = !mine.site
const link = new (isDemo ? pretend.Link : line.Link)(follow, mine.site)
/** You feel what happens, so you needn't look. */
const feel = (...pattern) => { try { navigator.vibrate?.(pattern) } catch {} }
let mood = 'idle', said = '', hearing = null, shown = null, reads = false, code = '', touched = Date.now()

const isShort = words => words.split(/\s+/).length <= 2 && words.length <= 14
/** What the Mac said in a word or two, and all of it for whoever taps. */
function result(turn) {
  const all = turn.answer.replace(/\*\*/g, '').trim(), first = all.split('\n')[0].replace(/[`#]/g, '').replace(/^[ .:]+|[ .:]+$/g, '')
  return [turn.state === 'stopped' ? 'Stopped' : first && isShort(first) ? first : turn.state === 'failed' ? 'Didn’t work' : 'Done', all === first && isShort(first) ? '' : all]
}

/** One look at everything: what it says, what it shows whole, and what the two buttons do. */
function look() {
  const { status, state } = link, card = status === 'on' && state.cards[0], turn = (state.turns ?? []).find(one => one.id === shown)
  if (code) return { mood: 'idle', whole: code.match(/.{4}/g).join('\n'), kind: 'signs' }
  if (status !== 'on') return { mood: 'away', say: status === 'away' ? 'No Mac' : 'Looking' }
  if (card) {
    const reply = word => () => { link.send({ reply: { card: card.id, _1: word } }); state.cards = state.cards.slice(1) }
    return { mood: 'asking', say: isShort(card.title) ? card.title : 'Go ahead?', more: [card.title, card.detail].filter(Boolean).join('\n'), kind: 'code', yes: reply('yes'), no: reply('no'), slow: true }
  }
  if (hearing) return { mood: 'hearing', say: 'Listening', whole: said, no: () => { const ear = hearing; hearing = null; said = ''; ear.stop() } }
  if (said) return { mood: 'said', whole: said, no: () => { said = '' }, yes: () => { link.send({ ask: { _0: said } }); said = '' } }
  if (turn?.state === 'working') return { mood: 'working', say: 'On it', no: () => link.send({ stop: { _0: turn.id } }) }
  if (turn) { const [say, more] = result(turn); return { mood: turn.state === 'done' ? 'done' : 'failed', say, more, no: () => { shown = null } } }
  return { mood: 'idle', say: 'Just talk' }
}
let now = {}, last = ''
function draw() {
  now = look()
  if (!now.more) reads = false
  const whole = now.whole || (reads ? now.more : '')
  mood = stage.dataset.mood = now.mood
  stage.classList.toggle('reads', !!whole)
  stage.classList.toggle('rests', !now.yes && !now.no && !whole)
  const say = now.say ?? ''
  if (say !== last) { last = $('say').textContent = say; $('say').className = ''; void $('say').offsetWidth; $('say').className = 'fresh' }
  if ($('whole').textContent !== whole) $('whole').textContent = whole
  $('whole').hidden = !whole
  $('whole').className = [now.kind ?? '', whole.length > 64 ? 'much' : ''].join(' ')
  $('yes').hidden = !now.yes
  $('no').hidden = !now.no
  $('petals').disabled = !['idle', 'done', 'failed'].includes(mood) || !!code || !isDemo && !Ear
}

// The two buttons. A Charm hangs from a bag, so a yes has to be meant.

let filling = 0, full = null
function press(event) {
  if (filling) return
  // The whole command unfolds as you reach for the answer.
  if (now.slow) { reads = true; draw() }
  const time = now.slow ? READ : HOLD, does = now.yes
  $('wash').style.setProperty('--hold', `${time}ms`)
  $('wash').className = 'grows'
  $('yes').classList.add('held')
  feel(10)
  full = { at: event.timeStamp + time, go() { release(); $('wash').className = 'clears'; reads = false; feel(20, 50, 30); does?.(); draw() } }
  filling = setTimeout(full.go, time)
}
/** A busy page hears the finger leave before its own clock rings. What counts is how long the finger was there. */
function release(event) {
  clearTimeout(filling)
  const done = full
  filling = 0
  full = null
  $('yes').classList.remove('held')
  if ($('wash').className === 'grows') $('wash').className = ''
  if (event?.type === 'pointerup' && done && event.timeStamp >= done.at) done.go()
}
$('yes').onpointerdown = press
for (const end of ['pointerup', 'pointerleave', 'pointercancel', 'blur', 'keyup']) $('yes').addEventListener(end, release)
$('yes').onkeydown = event => { if (/^(Enter| )$/.test(event.key)) press(event) }
$('no').onclick = () => { feel(8); reads = false; now.no?.(); draw() }
$('say').onclick = $('whole').onclick = () => { if (now.more) { feel(8); reads = !reads; draw() } }

// Your words

const Ear = globalThis.SpeechRecognition ?? globalThis.webkitSpeechRecognition
const SAMPLES = ['Is the build green?', 'Fix the failing test and push my branch', 'Put today’s screenshots into one PDF', 'Run my tests']
function hear(words) { if (!words.trim()) return; said = words.trim().slice(0, 4000); feel(15, 60, 15); draw() }
$('petals').onclick = () => {
  feel(12)
  shown = null
  if (isDemo) {
    // Nobody listens in the demo, so it plays somebody talking.
    const words = SAMPLES[0].split(' ')
    SAMPLES.push(SAMPLES.shift())
    said = ''
    const talk = setInterval(() => { if (words.length) said = `${said} ${words.shift()}`.trim(); else { clearInterval(talk); hearing = null; hear(said) } draw() }, 260)
    hearing = { stop: () => clearInterval(talk) }
    return draw()
  }
  const ear = hearing = new Ear()
  ear.lang = navigator.language
  ear.interimResults = true
  said = ''
  ear.onresult = event => { if (hearing === ear) { said = [...event.results].map(one => one[0].transcript).join(''); draw() } }
  ear.onend = () => { if (hearing === ear) { hearing = null; hear(said) } draw() }
  try { ear.start() } catch { hearing = null }
  draw()
}
/** What Muse left for us. It only ever becomes words on the screen: nothing goes to the Mac until it's held. */
async function fetchWords() {
  if (isDemo || document.hidden || link.status !== 'on' || said || hearing) return
  try {
    const answer = await fetch('./actions', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ action: 'take', args: {} }) }), got = await answer.json()
    const words = got.words ?? got.result?.words ?? got.data?.words
    if (typeof words === 'string') hear(words)
  } catch {}
}
setInterval(fetchWords, 1500)

// The Mac

/** A new job, or one that just finished, comes to the front. */
const before = new Map()
let asked = null
function follow() {
  // It's in, so the signs have done their work.
  if (code && link.status === 'on') { code = ''; feel(15, 60, 25) }
  if (link.status === 'refused' && !code) link.forget()
  if (!link.home) return fresh()
  const turns = link.state.turns ?? []
  for (const turn of turns) {
    const was = before.get(turn.id)
    if (was === undefined ? turn.state === 'working' || before.size : was === 'working' && turn.state !== 'working') {
      shown = turn.id
      reads = false
      if (was) feel(...(turn.state === 'done' ? [15, 70, 30] : [40]))
    }
    before.set(turn.id, turn.state)
  }
  if (turns.length && !before.has(shown)) shown = null
  const card = link.state.cards?.[0]?.id
  if (card && card !== asked) { reads = false; release(); feel(30, 80, 30) }
  asked = card
  draw()
}
link.trouble = () => feel(40)

/** Twelve signs to type on the Mac. New ones every ten minutes, so nobody has long to guess. */
let renewing = 0
async function fresh() {
  clearTimeout(renewing)
  code = [...crypto.getRandomValues(new Uint8Array(12))].map(one => line.SIGNS[one % 16]).join('')
  draw()
  const mineNow = code, home = await line.typed(code, mine.room, mine.mac)
  if (code !== mineNow) return
  link.pair({ ...home, isNew: true })
  renewing = setTimeout(() => { if (code) fresh() }, 600000)
}
// Somebody is typing, so it doesn't get slower at knocking.
setInterval(() => { if (code) link.wait = 1500 }, 1000)

// The page itself

function fit() { stage.style.setProperty('--fit', Math.min(innerWidth, innerHeight) / 480) }
addEventListener('resize', fit)
addEventListener('pointerdown', () => { touched = Date.now() }, true)
addEventListener('contextmenu', event => event.preventDefault())
addEventListener('pagehide', () => link.stop())
document.addEventListener('visibilitychange', () => { if (document.hidden) link.stop(); else if (link.home) link.start() })
fit()
if (!link.home || link.home.isNew) fresh(); else link.start()
draw()
// Nobody looks at an idle one for long, so it hardly moves then and spares the battery.
const feeling = () => ({ loud: mood === 'hearing' ? .8 : 0, works: mood === 'working', asks: mood === 'asking', rests: ['idle', 'done', 'away'].includes(mood) && Date.now() - touched > 20000 })
grow($('bloom'), feeling)
sky($('sky'), feeling, stage)
