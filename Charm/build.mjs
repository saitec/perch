// SPDX-License-Identifier: GPL-3.0-or-later
//
//  Puts everything the Charm needs into one file, Charm/Perch.html, because a
//  Charm's page can load nothing else. `node Charm/build.mjs`. With --check it
//  only says whether that file is up to date.

import { readFileSync, writeFileSync } from 'node:fs'

const root = new URL('..', import.meta.url).pathname, read = (name, how = 'utf8') => readFileSync(root + name, how)
const data = (name, kind) => `data:${kind};base64,${read(name, 'base64')}`

/** A module becomes a value, so names in one can't meet names in another. */
function module(name, file) {
  const out = []
  const body = read(file).replace(/^export (?=(?:async )?(?:const|function|class) (\w+))/gm, '').trimEnd()
  for (const [, one] of read(file).matchAll(/^export (?:async )?(?:const|function|class) (\w+)/gm)) out.push(one)
  return `const ${name} = (() => {\n${body}\nreturn { ${out.join(', ')} }\n})()`
}
const script = [
  module('line', 'Web/public/line.js'), module('pretend', 'Site/pretend.js'),
  module('bloomModule', 'Web/public/bloom.js'), module('skyModule', 'Web/public/sky.js'),
  'const { grow } = bloomModule, { sky } = skyModule',
  read('Charm/charm.js').replace(/^import .*\n/gm, ''),
].join('\n\n')
const page = read('Charm/index.html').replace('/*style*/', () => read('Charm/charm.css').replace('figtree.woff2', () => data('Web/public/figtree.woff2', 'font/woff2'))).replace('/*script*/', () => '\n' + script)
if (/<\/script/i.test(script)) throw new Error('The script would end too early')

if (process.argv.includes('--check')) {
  if (read('Charm/Perch.html') !== page) { console.error('Charm/Perch.html is old. Run node Charm/build.mjs'); process.exit(1) }
  console.log('Charm/Perch.html is up to date')
} else { writeFileSync(`${root}Charm/Perch.html`, page); console.log(`Made Charm/Perch.html, ${Math.round(page.length / 1024)} KB`) }
