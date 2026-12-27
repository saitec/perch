// SPDX-License-Identifier: GPL-3.0-or-later
//
//  A pretend Mac for the public demo. build.mjs puts it where line.js goes in
//  the web app, so everything else on that page is the real thing. It talks to
//  nobody and does nothing.

const wait = time => new Promise(done => setTimeout(done, time))
const id = () => crypto.randomUUID().toUpperCase()
const SUM = { plus: '+', '+': '+', minus: '-', '-': '-', times: '×', x: '×', '×': '×', '*': '×', 'divided by': '÷', '/': '÷' }

/** What happens at once, like Sentence.swift on the Mac. Null means it's a job. */
export function quick(words) {
  const said = words.toLowerCase().replace(/[?.!’']/g, one => (/[’']/.test(one) ? '' : one === '.' ? '.' : '')).trim()
  const sum = said.match(/^(?:whats |what is )?(-?\d+(?:\.\d+)?) ?(plus|minus|times|divided by|[+\-x×*/]) ?(-?\d+(?:\.\d+)?)$/)
  if (sum) {
    const [a, b] = [+sum[1], +sum[3]], sign = SUM[sum[2]]
    if (sign === '÷' && !b) return null
    return String(+{ '+': a + b, '-': a - b, '×': a * b, '÷': a / b }[sign].toFixed(6))
  }
  if (/^what time is it/.test(said)) return `It’s ${new Date().toLocaleTimeString([], { hour: 'numeric', minute: '2-digit' })}`
  if (said === 'take a screenshot') return 'Saved to your Desktop'
  if (said === 'lock my mac') return 'Locked'
  if (said === 'open my downloads') return 'Downloads is open'
  if (said === 'timer for 20 minutes') return '20 minutes, starting now'
  if (/^google /.test(said)) return `Searching for ${words.slice(7, 24)}`
  const place = said.match(/^(?:put|make) this (left|right|full screen)$/)
  if (place) return place[1] === 'full screen' ? 'It fills the screen' : `It’s on the ${place[1]}`
  const open = said.match(/^open (\w+)$/)
  if (open) return `${open[1][0].toUpperCase()}${open[1].slice(1)} is open`
  if (/dark mode/.test(said) && said.split(' ').length < 5) return 'Dark mode is on'
  const loud = said.match(/^volume (?:to )?(\d{1,2}|100)%?$/)
  if (loud) return `Volume at ${loud[1]}%`
  if (/^(play|pause)( music)?$/.test(said)) return said.startsWith('play') ? 'Music is playing' : 'Music is paused'
  return null
}
const PRETEND = 'This is a pretend Mac, so nothing really happened. A real one would have done it, behind your windows.'
/** What the pretend job says while it works, and what it leaves. */
export function plot(words) {
  const code = {
    'run my tests': [['Running the tests', 'Almost through'], 'All pass'], 'what changed today': [['Reading the commits', 'Writing it up'], 'Four commits'],
    'is the build green': [['Asking GitHub', 'Reading the log'], 'All green'], 'push my branch': [['Looking at the branch', 'Getting it ready'], 'It’s pushed'],
  }[words.toLowerCase().replace('?', '').replace(/^.* and (?=push my branch$)/, '')]
  if (code) return { steps: code[0], answer: `${code[1]}\n\n${PRETEND}`, card: /push my branch$/i.test(words) && { id: id(), title: 'Push it?', detail: 'git push -u origin notch-menu', offersAlways: false } }
  const said = words.toLowerCase(), pdf = /pdf/.test(said), who = words.match(/\bto ([A-Z]\w+)/)?.[1]
  const thing = pdf ? 'PDF' : /mail|message|letter/.test(said) ? 'letter' : /report|sum|table|spend/.test(said) ? 'report' : 'result'
  const steps = [/screenshot|photo|picture/.test(said) ? 'Finding the pictures' : /hotel|web|page|find|compare/.test(said) ? 'Reading the web' : 'Looking around', `Making the ${thing}`]
  const risky = /\b(send|mail|email|post|buy|pay|delete|push)\b/.test(said)
  const card = risky && { id: id(), title: /delete/.test(said) ? 'Delete them?' : /buy|pay/.test(said) ? 'Pay for it?' : `Send the ${thing}?`, detail: pdf ? `To ${who ?? 'Ada'}, in Mail: Screenshots.pdf, 12 pages` : words, offersAlways: false }
  const answer = `${risky && who ? `Sent to ${who}` : `Your ${thing} is ready`}\n\n${PRETEND}`
  return { steps, card, answer }
}

export const invite = () => null
export class Link {
  home = { name: 'Pretend Mac' }; status = 'none'
  state = { name: 'Pretend Mac', canTouch: true, canSee: true, turns: [], cards: [] }
  constructor(told) { this.told = told }
  become(status) { this.status = status; this.told() }
  start() { this.become('on') }
  stop() {}
  pair() { this.start() }
  forget() { this.state.turns = []; this.state.cards = []; this.start() }
  change(turn, news) { Object.assign(turn, news); this.told() }

  send(words) {
    if (words.ask) this.ask(words.ask._0)
    const turn = this.state.turns.find(one => one.id === (words.stop ?? words.tidy)?._0)
    if (words.stop && turn) { this.state.cards = []; this.change(turn, { state: 'stopped', step: undefined, answer: '' }) }
    if (words.reply) this.yes?.(words.reply._1 !== 'no')
    if (words.tidy && turn) setTimeout(() => this.change(turn, { mess: { windows: { windows: 0, files: 1 }, files: { windows: turn.mess.windows, files: 0, undo: true }, undo: { windows: turn.mess.windows, files: 1 } }[words.tidy._1] }), 350)
    if (words.watch?.width) fetch('mac.jpg').then(one => one.blob()).then(one => this.screen?.(one)).catch(() => {})
  }
  async ask(words) {
    const turn = { id: id(), ask: words, answer: '', state: 'working', step: 'Thinking', trail: [], files: [] }, isOver = () => turn.state !== 'working'
    this.state.turns = [...this.state.turns, turn].slice(-6)
    this.told()
    const now = quick(words)
    if (now) { await wait(250); return this.change(turn, { state: 'done', step: undefined, answer: now }) }
    const { steps, card, answer } = plot(words)
    for (const [step, time] of [[steps[0], 700], [steps[1], 2300]]) { await wait(time); if (isOver()) return; this.change(turn, { step }) }
    await wait(3000)
    if (isOver()) return
    if (card) {
      this.state.cards = [card]
      this.told()
      const yes = await new Promise(done => { this.yes = done })
      if (isOver()) return
      if (!yes) return this.change(turn, { state: 'done', step: undefined, answer: 'Left as it was', mess: { windows: 1, files: 1 } })
      this.change(turn, { step: 'On it' })
      await wait(900)
    }
    this.change(turn, { state: 'done', step: undefined, answer, mess: { windows: 2, files: 1 } })
  }
}
