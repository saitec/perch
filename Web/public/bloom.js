// SPDX-License-Identifier: GPL-3.0-or-later
//
//  The bloom, drawn live: four petals of glass around an arrow. The same shape
//  as Bloom.swift and Mac/art/bloom.py. It breathes when it waits, swells with
//  your voice, turns while it works and goes warm when it needs a yes.

const PETALS = 4, SHARP = 12, STEPS = 160, still = matchMedia('(prefers-reduced-motion: reduce)').matches
const COOL = { fill: ['#7deaff', '#45d3fb', '#2ea5f7', '#3b7df2', '#5b6ef5'], deep: [75, 87, 238], wall: [200, 248, 255], line: '#5f8be0' }
const WARM = { fill: ['#ffe9a8', '#ffc56b', '#ff9a5f', '#fb6f78', '#c65ad6'], deep: [190, 70, 200], wall: [255, 240, 214], line: '#e08a7a' }
const ARROW = [[0, -.56], [.52, .46], [0, .2], [-.52, .46]]

export function grow(canvas, mood) {
  const pen = canvas.getContext('2d'), size = canvas.width, middle = size / 2
  let swell = 0, turn = 0, spin = 0, heat = 0, last = performance.now(), asked = last

  const outline = (time, grown) => {
    pen.beginPath()
    for (let step = 0; step <= STEPS; step++) {
      const way = step / STEPS * 2 * Math.PI
      let sum = 0
      for (let one = 0; one < PETALS; one++) {
        const near = Math.cos(way - Math.PI / 4 - 2 * Math.PI * one / PETALS - turn)
        // Each petal has its own breath, one after the other.
        if (near > 0) sum += (near * (1 + (.012 + .075 * swell) * Math.sin(time * (1.3 + 2.2 * swell) - one * Math.PI / 2))) ** SHARP
      }
      const far = sum ** (1 / SHARP) * size * .392 * grown
      pen.lineTo(middle + Math.cos(way) * far, middle + Math.sin(way) * far)
    }
    pen.closePath()
  }
  const paint = colours => {
    const fill = pen.createLinearGradient(size * .56, size * .14, size * .44, size * .88)
    colours.fill.forEach((one, at) => fill.addColorStop([0, .3, .52, .72, 1][at], one))
    pen.fillStyle = fill
    pen.fillRect(0, 0, size, size)
    const deep = pen.createRadialGradient(size * .54, size * .72, 0, size * .54, size * .72, size * .2)
    deep.addColorStop(0, `rgba(${colours.deep},.6)`)
    deep.addColorStop(1, `rgba(${colours.deep},0)`)
    pen.fillStyle = deep
    pen.fillRect(0, 0, size, size)
    // Many thin veils of white make one soft wall.
    for (let veil = 18; veil > 0; veil--) {
      const wide = veil / 18
      pen.lineWidth = size * .185 * wide
      pen.strokeStyle = wide > .62 ? `rgba(${colours.wall},.10)` : 'rgba(255,255,255,.24)'
      pen.stroke()
    }
    pen.lineWidth = size * .007
    pen.strokeStyle = colours.line
    pen.stroke()
  }

  const draw = now => {
    const { loud = 0, works = false, asks = false, rests = false } = mood(), pace = Math.min((now - last) / 1000, .1), time = now / 1000, late = now - asked
    last = now
    const ease = 1 - Math.exp(-pace * 5)
    swell += ((works ? .45 : 0) + loud - swell) * ease
    spin += ((works ? .9 : 0) - spin) * ease
    heat += ((asks ? 1 : 0) - heat) * ease
    turn = (turn + spin * pace) % (Math.PI / 2)
    // Coming to rest, it settles on its own four corners.
    if (!works) turn += ((turn > Math.PI / 4 ? Math.PI / 2 : 0) - turn) * ease * .6

    pen.clearRect(0, 0, size, size)
    pen.save()
    outline(time, 1 + .03 * swell)
    pen.shadowColor = heat > .5 ? 'rgba(120,30,60,.35)' : 'rgba(20,60,190,.35)'
    pen.shadowBlur = size * .05
    pen.shadowOffsetY = size * .025
    pen.fillStyle = '#fff'
    pen.fill()
    pen.shadowColor = 'transparent'
    pen.clip()
    paint(COOL)
    if (heat > .01) { pen.globalAlpha = heat; paint(WARM); pen.globalAlpha = 1 }
    pen.restore()

    const lift = works ? -Math.abs(Math.sin(time * 2.6)) * size * .022 : 0, point = ([x, y]) => [middle + x * size * .2, size * .503 + y * size * .2 + lift]
    const dark = pen.createLinearGradient(0, size * .37, 0, size * .64)
    ;['#0a5a78', '#043a74', '#030a62', '#02003c'].forEach((one, at) => dark.addColorStop([0, .4, .75, 1][at], one))
    pen.beginPath()
    ARROW.forEach((one, at) => pen[at ? 'lineTo' : 'moveTo'](...point(one)))
    pen.closePath()
    pen.fillStyle = pen.strokeStyle = dark
    pen.lineJoin = 'round'
    pen.lineWidth = size * .068
    pen.fill()
    pen.stroke()
    // Waiting needs half the pictures, and a hidden page none.
    const wait = still || rests ? 400 : swell < .02 && spin < .02 ? 25 : 0, next = () => { asked = performance.now(); requestAnimationFrame(draw) }
    // Where pictures come late, it leaves twice that time for everything else.
    if (late > 60) setTimeout(next, Math.max(wait, Math.min(late * 2, 400))); else if (wait) setTimeout(next, wait); else next()
  }
  draw(last)
}
