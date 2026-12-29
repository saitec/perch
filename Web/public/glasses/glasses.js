// SPDX-License-Identifier: GPL-3.0-or-later
//
//  Perch on the lens of a pair of glasses. A page here gets arrow keys and a
//  press, from the wristband or the frame, and a field that opens the glasses'
//  own dictation. Your words wait for a press. A question needs two: one to see
//  the whole command, and then a step across to the yes.

import * as line from '../line.js'
import { grow } from '../bloom.js'
import { sky } from '../sky.js'

const $ = id => document.getElementById(id), stage = $('stage'), whole = $('whole'), ask = $('ask'), CALM = 450
/** The Mac's room comes with the address, and is remembered in case the address gets shorter. It opens nothing by itself. */
const isRoom = words => /^[0-9a-f]{64}$/.test(words ?? '')
let room = new URLSearchParams(location.search).get('r')
try { if (isRoom(room)) localStorage.setItem('perch room', room); else room = localStorage.getItem('perch room') } catch {}
const hasRoom = isRoom(room)
const isDemo = !line.typed, link = new line.Link(follow)
let said = '', shown = null, reads = false, code = '', touched = Date.now()

const brief = words => words.split(/\s+/).length <= 4 && words.length <= 24
/** What the Mac said in four words, and all of it for whoever wants to read. */
function result(turn) {
  const all = turn.answer.replace(/\*\*/g, '').trim(), first = all.split('\n')[0].replace(/[`#]/g, '').replace(/^[ .:]+|[ .:]+$/g, ''), fits = first && brief(first)
  return [turn.state === 'stopped' ? 'Stopped' : fits ? first : turn.state === 'failed' ? 'Didn’t work' : 'Done', all === first && fits ? '' : all]
}
const isBelow = () => whole.scrollTop + whole.clientHeight < whole.scrollHeight - 4

/** One look at everything: what it says, what it shows whole, what the buttons do, and where the first press goes. */
function look() {
  const { status, state } = link, card = status === 'on' && state.cards[0], turn = (state.turns ?? []).find(one => one.id === shown)
  if (code) return { id: 'code', mood: 'idle', whole: code.match(/.{4}/g).join('\n'), kind: 'signs' }
  if (!link.home && !isDemo) return { id: 'lost', mood: 'away', say: 'Scan your Mac' }
  if (status !== 'on') return { id: 'away', mood: 'away', say: status === 'away' ? 'Can’t reach it' : 'Looking for it' }
  if (card) {
    const reply = word => () => { link.send({ reply: { card: card.id, _1: word } }); state.cards = state.cards.slice(1); close() }
    const all = [card.title, card.detail].filter(Boolean).join('\n')
    if (!reads) return { id: card.id, mood: 'asking', say: brief(card.title) ? card.title : 'Go ahead?', no: reply('no'), yes: ['Look', open], first: 'yes' }
    // The yes is only there once the end of the command was. And never where your finger already is.
    return { id: card.id, mood: 'asking', whole: all, kind: 'code', no: reply('no'), yes: isBelow() ? ['More', page] : ['Yes', reply('yes')], first: isBelow() ? 'yes' : 'no' }
  }
  if (said) return { id: said, mood: 'said', whole: said, no: () => { said = '' }, yes: ['Send', () => { link.send({ ask: { _0: said } }); said = '' }], first: 'yes' }
  if (turn?.state === 'working') return { id: turn.id, mood: 'working', say: turn.step && brief(turn.step) ? turn.step : 'On it', no: () => link.send({ stop: { _0: turn.id } }), asks: true, first: 'ask' }
  if (turn) {
    const [say, more] = result(turn), mood = turn.state === 'done' ? 'done' : 'failed', no = () => { shown = null; close() }
    if (reads && more) return { id: turn.id, mood, whole: more, no, yes: isBelow() && ['More', page], first: isBelow() ? 'yes' : 'no' }
    return { id: turn.id, mood, say, no, yes: more && ['Read', open], asks: !more, first: more ? 'yes' : 'ask' }
  }
  return { id: 'idle', mood: 'idle', say: 'Ready', asks: true, first: 'ask' }
}

let now = {}, last = '', before = '', since = 0
function draw() {
  now = look()
  // How much is below can only be known once it's there.
  const words = now.whole ?? '', isNew = whole.textContent !== words
  stage.dataset.mood = now.mood
  stage.classList.toggle('reads', !!words)
  whole.hidden = !words
  if (isNew) { whole.textContent = words; whole.className = [now.kind ?? '', words.length > 70 ? 'much' : ''].join(' '); whole.scrollTop = 0; now = look() }
  const say = now.say ?? ''
  if (say !== last) { last = $('say').textContent = say; $('say').className = say.length > 15 ? 'long' : ''; void $('say').offsetWidth; $('say').classList.add('fresh') }
  $('no').hidden = !now.no
  ask.hidden = !now.asks
  $('yes').hidden = !now.yes
  $('yes').textContent = now.yes?.[0] ?? ''
  // Something else to press: the first press goes where it does the least harm.
  const means = [now.id, now.mood, now.yes?.[0], now.kind].join()
  if (means !== before) {
    before = means
    since = performance.now()
    // Whoever is just talking to the field keeps it.
    if (document.activeElement !== ask || ask.hidden) (now.first ? $(now.first) : document.activeElement)?.[now.first ? 'focus' : 'blur']({ preventScroll: true })
  }
}
/** A press that was meant for what stood here a moment ago does nothing. What counts is when you pressed, not when a busy lens got to it. */
const press = does => event => { touched = Date.now(); draw(); if (event.timeStamp - since > CALM) { does()?.(); draw() } }
$('no').onclick = press(() => now.no)
$('yes').onclick = press(() => now.yes?.[1])

// Reading is one step in, so going back is one step out.
function open() { reads = true; history.pushState({ reads }, '') }
function close() { if (reads) { reads = false; if (history.state?.reads) history.back() } }
function page() { whole.scrollTop += whole.clientHeight * .8 }
addEventListener('popstate', () => { reads = false; draw() })
whole.onscroll = () => draw()

// Across moves between the buttons, up and down through the words.
addEventListener('keydown', event => {
  touched = Date.now()
  const way = { ArrowLeft: -1, ArrowUp: -1, ArrowRight: 1, ArrowDown: 1 }[event.key]
  if (!way || (document.activeElement === ask && ask.value)) return
  event.preventDefault()
  if (/Up|Down/.test(event.key) && !whole.hidden) { whole.scrollTop += way * whole.clientHeight * .4; return }
  const all = [...document.querySelectorAll('.row > :not([hidden])')], at = all.indexOf(document.activeElement)
  all[at < 0 ? 0 : Math.min(Math.max(at + way, 0), all.length - 1)]?.focus({ preventScroll: true })
})

// Your words

/** They only ever become words on the lens. Nothing goes to the Mac until you press. */
function hear(words) {
  words = words.trim().slice(0, 4000)
  if (!words || code || link.status !== 'on') return false
  if (!link.state.cards?.length) close()
  said = words
  shown = null
  draw()
  return true
}
ask.onchange = () => { const words = ask.value; ask.value = ''; ask.blur(); hear(words) }
/** Where the glasses let Meta AI use a page: "Ask my Mac to…" puts the words here. It can't send them, and it can't answer a question. */
if (document.modelContext) try {
  await document.modelContext.registerTool({
    name: 'ask_my_mac',
    description: 'Puts a task for the wearer’s own Mac on the lens, word for word. Use it when they want something done on their Mac. It isn’t sent until they press Send.',
    inputSchema: { type: 'object', properties: { words: { type: 'string', description: 'The task, exactly as they said it.' } }, required: ['words'] },
    async execute(input) { return { content: [{ type: 'text', text: link.state.cards?.length ? 'The Mac has a question first. Only they can answer it.' : hear(String(input?.words ?? '')) ? 'It’s on the lens. Press Send.' : 'The Mac isn’t connected.' }] } },
  })
} catch {}

// The Mac

/** A new job, or one that just finished, comes to the front. */
const seen = new Map()
let asked = null
function follow() {
  if (code && link.status === 'on') code = ''
  // Taken off the list on the Mac: it may ask to come in again, like anybody.
  if (link.status === 'refused' && !code) link.forget()
  if (!link.home && !isDemo) return fresh()
  const turns = link.state.turns ?? []
  for (const turn of turns) {
    const was = seen.get(turn.id)
    if (was === undefined ? turn.state === 'working' || seen.size : was === 'working' && turn.state !== 'working') { shown = turn.id; close() }
    seen.set(turn.id, turn.state)
  }
  if (turns.length && !seen.has(shown)) shown = null
  const card = link.state.cards?.[0]?.id
  if (card !== asked) { asked = card; close() }
  draw()
}

/** Twelve signs to type on the Mac. New ones every ten minutes, so nobody has long to guess. */
let renewing = 0
async function fresh() {
  clearTimeout(renewing)
  if (!hasRoom) return draw()
  const mine = code = [...crypto.getRandomValues(new Uint8Array(12))].map(one => line.SIGNS[one % 16]).join('')
  draw()
  const home = await line.typed(mine, room)
  if (code !== mine) return
  link.pair({ ...home, isNew: true })
  renewing = setTimeout(() => { if (code) fresh() }, 600000)
}
// Somebody is typing, so it doesn't get slower at knocking.
setInterval(() => { if (code) link.wait = 1500 }, 1000)

// The page itself

addEventListener('pagehide', () => link.stop())
addEventListener('pageshow', event => { if (event.persisted) link.start() })
document.addEventListener('visibilitychange', () => { if (document.hidden) link.stop(); else if (link.home) link.start() })
if (history.state?.reads) history.replaceState(null, '')
if (!isDemo && (!link.home || link.home.isNew || (hasRoom && link.home.room !== room))) fresh(); else link.start()
draw()
// Nobody looks at an idle lens for long, so it hardly moves then and spares the battery.
const feeling = () => { const { mood } = stage.dataset; return { loud: 0, works: mood === 'working', asks: mood === 'asking', rests: ['idle', 'done', 'away'].includes(mood) && Date.now() - touched > 12000 } }
grow($('bloom'), feeling)
sky($('sky'), feeling, $('sky'))
