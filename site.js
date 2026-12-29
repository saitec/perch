// SPDX-License-Identifier: GPL-3.0-or-later
import { grow } from './try/bloom.js'
import { sky } from './try/sky.js'

const still = matchMedia('(prefers-reduced-motion: reduce)').matches, resting = () => ({ loud: 0, works: false, asks: false })
grow(document.getElementById('bloom'), resting)
sky(document.getElementById('sky'), resting)
const film = document.querySelector('video')
if (still) { film.removeAttribute('autoplay'); film.pause() }

// The chips type into the web app on the phone, and it does the rest.
const phone = document.querySelector('.phone iframe')
for (const chip of document.querySelectorAll('.asks button')) chip.onclick = () => {
  const page = phone.contentDocument, field = page?.getElementById('words')
  if (!field) return
  field.value = chip.textContent
  page.getElementById('ask').requestSubmit()
  if (innerWidth <= 860) phone.scrollIntoView({ behavior: still ? 'auto' : 'smooth', block: 'center' })
}

// What anybody between the two would see: random signs.
const wire = document.getElementById('wire'), SIGNS = 'abcdef0123456789:.=+*^', some = count => Array.from({ length: count }, () => SIGNS[Math.random() * SIGNS.length | 0]).join('')
const lines = Array.from({ length: 4 }, () => some(90))
const show = () => { wire.textContent = lines.join('\n') }
show()
if (!still) setInterval(() => { if (document.hidden) return; lines.forEach((line, at) => { lines[at] = at % 2 ? line.slice(1) + some(1) : some(1) + line.slice(0, -1) }); show() }, 90)
