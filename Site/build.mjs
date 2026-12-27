// SPDX-License-Identifier: GPL-3.0-or-later
//
//  Puts the public site together in build/site: these pages, and the real web
//  app with a pretend Mac under try/. `node Site/build.mjs`

import { cpSync, mkdirSync, rmSync, writeFileSync, readFileSync } from 'node:fs'

const root = new URL('..', import.meta.url).pathname, out = `${root}build/site/`
rmSync(out, { recursive: true, force: true })
mkdirSync(`${out}try`, { recursive: true })
for (const name of ['index.html', '404.html', 'site.css', 'site.js']) cpSync(`${root}Site/${name}`, out + name)
cpSync(`${root}Web/public`, `${out}try`, { recursive: true, filter: from => !/(_headers|share\.png|manifest\.webmanifest)$/.test(from) })
cpSync(`${root}Site/pretend.js`, `${out}try/line.js`)
cpSync(`${root}docs/pictures/still-working.jpg`, `${out}try/mac.jpg`)
// One page, two titles, and nothing to install from a demo.
const page = readFileSync(`${out}try/index.html`, 'utf8').replace('<title>Perch</title>', '<title>Try Perch, with a pretend Mac</title>').replace(/ *<link rel="manifest".*\n/, '').replace(/ *<meta property="og:image".*\n/, '')
writeFileSync(`${out}try/index.html`, page)
// The Charm's app is one file already, with a pretend Mac inside.
mkdirSync(`${out}charm`)
cpSync(`${root}Charm/Perch.html`, `${out}charm/index.html`)
mkdirSync(`${out}pictures`)
for (const name of ['icon.png', 'still-working.jpg', 'still-asking.jpg', 'still-done.jpg', 'share.jpg']) cpSync(`${root}docs/pictures/${name}`, `${out}pictures/${name}`)
for (const name of ['perch.webm', 'perch.mp4', 'poster.jpg']) cpSync(`${root}docs/film/${name}`, out + name)
// Without this GitHub looks for a Jekyll blog.
writeFileSync(`${out}.nojekyll`, '')
console.log('Made build/site')
