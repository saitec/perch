// SPDX-License-Identifier: GPL-3.0-or-later
//
//  What you see in the browser: the bloom, one line, one field. Never more than
//  four words of ours at a time, like Brief.swift on the Mac.

import { Link, invite } from './line.js'
import { grow } from './bloom.js'
import { sky } from './sky.js'
import { Ideas } from './ideas.js'

const $ = id => document.getElementById(id)
const link = new Link(draw)
let offered = null, shown = null, isReading = false, trouble = null, hearing = null, heard = ''

// Words

const pieces = words => words.split(/\s+/).filter(Boolean)
const isBrief = words => pieces(words).length <= 4 && words.length <= 34
function result(turn) {
  const [first = '', ...rest] = turn.answer.split('\n'), opening = first.replace(/[*`#]/g, '').replace(/^[ .:]+|[ .:]+$/g, '')
  const headline = turn.state === 'stopped' ? 'Stopped' : opening && isBrief(opening) ? opening : turn.state === 'failed' ? 'Didn’t work' : 'Done'
  return [headline, (isBrief(opening) ? rest.join('\n') : turn.answer).replace(/\*\*/g, '').trim()]
}

// Drawing

function icon(name) {
  const svg = document.createElementNS('http://www.w3.org/2000/svg', 'svg'), use = document.createElementNS(svg.namespaceURI, 'use')
  use.setAttribute('href', '#i-' + name)
  svg.append(use)
  return svg
}
function pill(words, name, act, kind = '') {
  const one = document.createElement(typeof act === 'string' ? 'a' : 'button')
  one.className = 'pill ' + kind
  if (name) one.append(icon(name))
  one.append(words)
  if (typeof act === 'string') one.href = act; else one.onclick = act
  return one
}
const ideas = new Ideas($('ideas'), icon, words => { ideas.close(); ask(words); draw() }, () => { ideas.close(); draw() })
function browse() {
  if (ideas.isOpen) ideas.close()
  else ideas.open((link.state.turns ?? []).map(one => one.ask).filter(isBrief))
  draw()
}
let last = ''
function draw() {
  const { status, state } = link, on = status === 'on', card = on && state.cards[0]
  const turns = state.turns ?? [], turn = turns.find(one => one.id === shown) ?? null
  let mood = 'idle', say = '', chips = [], whole = ''

  if (offered) {
    [mood, say] = ['done', `Is ${pieces(offered.name).slice(0, 2).join(' ')} yours?`]
    chips = [pill('No', '', () => { offered = null; draw() }, 'wide'), pill('Yes', '', () => { const home = offered; offered = null; link.pair(home) }, 'solid wide')]
  } else if (status === 'none') {
    [mood, say] = ['hello', 'Perch']
    chips = [pill('Get it', '', 'https://github.com/saitec/perch/releases/latest', 'solid'), pill('Paste link', '', paste)]
  } else if (!on) {
    [mood, say] = ['away', { looking: 'Looking for it', away: 'Can’t reach it', refused: 'Scan again' }[status]]
    if (status === 'refused') chips = [pill('Start over', '', () => link.forget(), 'solid')]
  } else if (card) {
    const brief = isBrief(card.title);
    [mood, say, whole] = ['asking', brief ? card.title : 'Go ahead?', brief ? card.detail : [card.title, card.detail].filter(Boolean).join('\n\n')]
    const reply = word => () => { link.send({ reply: { card: card.id, _1: word } }); state.cards = state.cards.slice(1); draw() }
    chips = [pill('No', '', reply('no'), 'wide'), ...(card.offersAlways ? [pill('Always', '', reply('always'))] : []), pill('Yes', '', reply('yes'), 'solid wide')]
  } else if (turn?.state === 'working') [mood, say] = ['working', turn.step ?? 'Thinking']
  else if (turn) {
    const [headline, more] = result(turn), left = turn.mess, tidy = what => event => { event.currentTarget.disabled = true; link.send({ tidy: { _0: turn.id, _1: what } }) };
    [mood, say] = [turn.state === 'done' ? 'done' : 'failed', headline]
    if (left?.windows) chips.push(pill('Close', 'window', tidy('windows')))
    if (left?.files) chips.push(pill('Delete', 'trash', tidy('files')))
    if (left?.undo) chips.push(pill('Undo', 'undo', tidy('undo')))
    if (more) { const one = pill('', 'more', () => { isReading = !isReading; draw() }, 'dot'); one.setAttribute('aria-label', 'Read it all'); one.setAttribute('aria-expanded', isReading); chips.push(one); whole = isReading ? more : '' }
  }
  if (trouble) say = trouble
  if (hearing) [mood, say, chips, whole] = ['hearing', pieces(heard).slice(-4).join(' ') || 'Listening', [], '']
  // The ideas are for a new task, so anything the Mac says goes before them.
  if (ideas.isOpen && (!on || card || offered || trouble || hearing)) ideas.close()
  if (ideas.isOpen) [mood, say, chips, whole] = ['ideas', '', [], '']

  document.body.dataset.mood = mood
  document.body.toggleAttribute('data-hearing', !!hearing)
  if ($('say').textContent !== say) { $('say').textContent = say; $('say').className = ''; void $('say').offsetWidth; $('say').className = 'fresh' }
  // Only when something changed, so a button never slips away under a finger.
  const now = JSON.stringify([chips.map(one => one.textContent), shown, card?.id, isReading, turn?.mess])
  if (now !== last) { $('chips').replaceChildren(...chips); last = now }
  $('whole').textContent = whole
  $('whole').hidden = !whole
  $('whole').className = card ? 'code' : ''
  $('where').textContent = status === 'none' || on || offered ? '' : link.home?.name ?? ''
  $('where').hidden = on
  $('ask').hidden = status === 'none' || !!offered
  $('peek').hidden = !on || !state.canSee
  $('leave').hidden = status === 'none' || !!offered || !$('peek').hidden
  // One button at the end of the bar: send what's typed, stop the job, or talk.
  const typed = !!$('words').value.trim(), stops = !typed && !hearing && !ideas.isOpen && turn?.state === 'working'
  $('ideas').hidden = !ideas.isOpen
  $('more').hidden = typed || hearing || stops
  $('more').setAttribute('aria-expanded', ideas.isOpen)
  $('more').setAttribute('aria-label', ideas.isOpen ? 'Close ideas' : 'Ideas')
  $('more').firstElementChild.firstElementChild.setAttribute('href', ideas.isOpen ? '#i-close' : '#i-ideas')
  $('stop').hidden = !stops
  $('send').hidden = !typed && !hearing && !ideas.isOpen
  $('talk').hidden = typed || hearing || stops || ideas.isOpen || !Ear
  $('petals').disabled = !Ear || !on || !!card || !!offered
  $('dots').replaceChildren(...(on && !card && turns.length > 1 ? turns.slice(-6) : []).map(one => {
    const dot = document.createElement('button')
    dot.setAttribute('aria-label', one.ask.slice(0, 60))
    dot.setAttribute('aria-current', one.id === shown)
    if (one.state === 'working') dot.className = 'busy'
    dot.onclick = () => { shown = one.id === shown && !ideas.isOpen ? null : one.id; isReading = false; ideas.close(); draw() }
    return dot
  }))
}
// A new job, or one that just finished, comes to the front.
const before = new Map()
function follow() {
  for (const turn of link.state.turns ?? []) {
    const was = before.get(turn.id)
    if (was === undefined ? turn.state === 'working' || before.size : was === 'working' && turn.state !== 'working') { shown = turn.id; isReading = false; ideas.close() }
    before.set(turn.id, turn.state)
  }
  if (link.state.turns?.length && !before.has(shown)) shown = null
  draw()
}
link.told = follow
link.trouble = words => { trouble = isBrief(words) ? words : 'Didn’t work'; draw(); setTimeout(() => { trouble = null; draw() }, 3500) }

// Asking

function ask(words) {
  words = words.trim()
  if (words && link.status === 'on') link.send({ ask: { _0: words } })
}
$('ask').onsubmit = event => { event.preventDefault(); if (hearing) return hearing.stop(); ask($('words').value || ideas.words); ideas.close(); $('words').value = ''; $('words').blur(); draw() }
$('words').oninput = () => { if ($('words').value) ideas.close(); draw() }
$('more').onclick = browse
// Arrows and Escape, like in the notch. Not while they choose between characters in Japanese or Chinese.
addEventListener('keydown', event => {
  if (event.isComposing || event.altKey || event.ctrlKey || event.metaKey || event.shiftKey || $('words').value || $('glass').open) return
  const step = { ArrowLeft: [-1, 0], ArrowRight: [1, 0], ArrowUp: [0, -1], ArrowDown: [0, 1] }[event.key]
  if (ideas.isOpen && step) ideas.look(...step)
  else if (ideas.isOpen && event.key === 'Escape') browse()
  else if (event.key === 'ArrowDown' && !$('more').hidden && !$('ask').hidden && link.status === 'on' && !link.state.cards.length) browse()
  else return
  event.preventDefault()
})
$('stop').onclick = () => link.send({ stop: { _0: shown } })
$('leave').onclick = $('quit').onclick = () => { if (confirm('Disconnect this browser?')) { $('glass').close(); link.forget() } }

const Ear = globalThis.SpeechRecognition ?? globalThis.webkitSpeechRecognition
$('talk').onclick = $('petals').onclick = () => {
  if (hearing) return hearing.stop()
  const ear = new Ear()
  ear.lang = navigator.language
  ear.interimResults = true
  let words = heard = ''
  ear.onresult = event => { words = heard = [...event.results].map(one => one[0].transcript).join(''); draw() }
  ear.onerror = event => { if (event.error === 'not-allowed') link.trouble('Allow the microphone') }
  ear.onend = () => { hearing = null; ask(words); draw() }
  hearing = ear
  try { ear.start() } catch { hearing = null }
  draw()
}

// Looking at the Mac

let picture = ''
link.screen = blob => { const old = picture; picture = $('view').src = URL.createObjectURL(blob); URL.revokeObjectURL(old) }
$('peek').onclick = () => { $('glass').showModal(); link.send({ watch: { width: Math.round(Math.min(innerWidth * devicePixelRatio, 1600)) } }) }
$('shut').onclick = () => $('glass').close()
$('glass').onclose = () => { link.send({ watch: {} }); $('view').removeAttribute('src') }
$('view').onclick = event => {
  const box = $('view').getBoundingClientRect(), spot = { x: (event.clientX - box.left) / box.width, y: (event.clientY - box.top) / box.height }
  link.send({ touch: { _0: { go: spot } } })
  link.send({ touch: { _0: { click: { right: false, count: 1 } } } })
}

// Coming in

function open(words) { offered = invite(words); if (!offered) link.trouble('Not a Perch link'); draw() }
async function paste() { try { open(await navigator.clipboard.readText()) } catch { link.trouble('Copy the link first') } }
function arrive() {
  if (!location.hash) return
  const words = location.href
  // The key leaves the address bar and the history at once.
  history.replaceState(null, '', location.pathname)
  open(words)
}
addEventListener('hashchange', arrive)
addEventListener('pagehide', () => link.stop())
document.addEventListener('visibilitychange', () => { if (document.hidden) link.stop(); else if (link.home) link.start() })
arrive()
link.start()
draw()

const mood = () => { const now = document.body.dataset.mood; return { loud: hearing ? .8 : 0, works: now === 'working', asks: now === 'asking' } }
grow($('bloom'), mood)
sky($('sky'), mood)
