// SPDX-License-Identifier: GPL-3.0-or-later
//
//  What you could ask, for when nothing comes to mind. The same shelves as
//  Ideas.swift, and check.js makes sure of it. Shelves slide across, sentences
//  slide up through one place that never moves.

const shelf = (name, icon, ...ideas) => ({ name, icon, ideas: ideas.map(([icon, words]) => ({ icon, words })) })
export const all = [
  shelf('Files', 'folder', ['screen', 'Tidy my desktop'], ['page', 'Screenshots to PDF'], ['down', 'Open my downloads'], ['trash', 'Empty the trash']),
  shelf('Web', 'globe', ['lines', 'Sum up this page'], ['find', 'Google today\'s news'], ['tabs', 'Compare my open tabs']),
  shelf('Windows', 'window', ['left', 'Put this left'], ['right', 'Put this right'], ['full', 'Make this full screen']),
  shelf('Code', 'code', ['check', 'Run my tests'], ['timer', 'What changed today?'], ['hammer', 'Is the build green?'], ['up', 'Push my branch']),
  shelf('Mac', 'screen', ['camera', 'Take a screenshot'], ['timer', 'Timer for 20 minutes'], ['lock', 'Lock my Mac']),
]
/** What you asked before comes first: the last five short ones, newest on top. */
export function shelves(asked) {
  const again = [...new Set([...asked].reverse())].slice(0, 5)
  return again.length ? [shelf('Again', 'again', ...again.map(words => ['again', words])), ...all] : all
}
const within = (one, end) => Math.min(Math.max(one, 0), end)

/** `box` holds the rail and the column. `pick` gets the sentence, `left` hears when somebody steps out. */
export class Ideas {
  shelves = null; shelf = 0; idea = 0
  constructor(box, icon, pick, left) {
    [this.box, this.icon, this.pick, this.left] = [box, icon, pick, left]
    this.rail = box.querySelector('.rail'); this.column = box.querySelector('.column')
    box.addEventListener('pointerdown', event => { this.from = event.isPrimary ? { x: event.clientX, y: event.clientY } : null; this.slid = this.moved = false })
    box.addEventListener('pointermove', event => this.slide(event))
    for (const end of ['pointerup', 'pointercancel']) addEventListener(end, () => { this.from = null })
    // A finger that slid didn't tap.
    box.addEventListener('click', event => { if (this.moved) { event.stopPropagation(); event.preventDefault() } }, true)
  }
  get isOpen() { return !!this.shelves }
  get words() { return this.shelves?.[this.shelf].ideas[this.idea].words ?? '' }
  open(asked) { [this.shelves, this.shelf, this.idea] = [shelves(asked), 0, 0]; this.fill(); this.stock(0); this.place() }
  close() { this.shelves = this.from = null }
  /** One step. Back past the first one steps out. */
  look(across, down) {
    if (!this.isOpen) return
    if (across < 0 && !this.shelf || down < 0 && !this.idea) return this.left()
    const shelf = within(this.shelf + across, this.shelves.length - 1), way = Math.sign(shelf - this.shelf)
    if (way) { [this.shelf, this.idea] = [shelf, 0]; this.stock(way) } else this.idea = within(this.idea + down, this.shelves[shelf].ideas.length - 1)
    this.place()
  }
  /** The ideas go with the finger, a step at a time. Only a new touch steps out. */
  slide({ clientX, clientY }) {
    if (!this.from || !this.isOpen) return
    const x = clientX - this.from.x, y = clientY - this.from.y, isAcross = Math.abs(x) > Math.abs(y), much = isAcross ? x : y
    if (Math.abs(much) > 12) this.moved = true
    if (Math.abs(much) < (isAcross ? 56 : 44)) return
    const by = much < 0 ? 1 : -1, out = by < 0 && !(isAcross ? this.shelf : this.idea)
    if (out && this.slid) return
    this.from = { x: clientX, y: clientY }; this.slid = true
    this.look(isAcross ? by : 0, isAcross ? 0 : by)
  }
  button(icon, act) {
    const one = document.createElement('button')
    one.type = 'button'
    one.append(this.icon(icon))
    one.onclick = act
    return one
  }
  fill() {
    this.rail.replaceChildren(...this.shelves.map((shelf, at) => { const one = this.button(shelf.icon, () => this.look(at - this.shelf, 0)); one.setAttribute('aria-label', shelf.name); return one }))
  }
  stock(way) {
    this.column.replaceChildren(...this.shelves[this.shelf].ideas.map(({ icon, words }, at) => {
      const one = this.button(icon, () => at === this.idea ? this.pick(words) : this.look(0, at - this.idea)), said = document.createElement('span')
      said.textContent = words
      one.append(said)
      return one
    }))
    // The old shelf is cut, and the new one drifts in from the side you went to.
    if (way) this.column.animate([{ opacity: .25, transform: `translateX(${matchMedia('(prefers-reduced-motion: reduce)').matches ? 0 : way * 20}px)` }, { opacity: 1, transform: 'none' }], { duration: 180, easing: 'cubic-bezier(0, .55, .45, 1)' })
  }
  place() {
    this.rail.style.transform = `translateX(${-(this.shelf + .5) * 64}px)`;
    [...this.rail.children].forEach((one, at) => one.setAttribute('aria-current', at === this.shelf));
    [...this.column.children].forEach((one, at) => {
      const away = at - this.idea
      one.style.transform = `translateY(${away * 60 + Math.sign(away) * 6}px)`
      one.className = away === 0 ? 'on' : away === 1 ? 'next' : ''
      one.inert = away !== 0 && away !== 1
    })
  }
}
