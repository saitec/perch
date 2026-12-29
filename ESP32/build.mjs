// SPDX-License-Identifier: GPL-3.0-or-later
//
//  Builds the firmware for every kind of chip and puts it where the setup page
//  looks: ESP32/out. `node ESP32/build.mjs <version> [pio] [names…]`

import { spawnSync } from 'node:child_process'
import { createHash } from 'node:crypto'
import { cpSync, mkdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs'

const [version = '0', pio = 'pio', ...some] = process.argv.slice(2), here = new URL('.', import.meta.url).pathname
// Where each chip looks for the first piece.
const CHIPS = { classic: ['ESP32', 0x1000], s3: ['ESP32-S3', 0], c3: ['ESP32-C3', 0], c6: ['ESP32-C6', 0] }
const names = some.length ? some : Object.keys(CHIPS)
if (spawnSync(pio, ['run', '-d', here, ...names.flatMap(one => ['-e', one])], { stdio: 'inherit', env: { ...process.env, PERCH_VERSION: version } }).status) process.exit(1)
rmSync(`${here}out`, { recursive: true, force: true })
mkdirSync(`${here}out`)
const chips = {}
for (const name of names) {
  const [chip, first] = CHIPS[name] ?? ['ESP32', 0x1000]
  chips[chip] = { files: [['bootloader', first], ['partitions', 0x8000], ['firmware', 0x10000]].map(([part, at]) => {
    const file = `${name}-${part}.bin`
    cpSync(`${here}.pio/build/${name}/${part}.bin`, `${here}out/${file}`)
    return { at, file, sha: createHash('sha256').update(readFileSync(`${here}out/${file}`)).digest('hex') }
  }) }
}
writeFileSync(`${here}out/manifest.json`, JSON.stringify({ version, chips }, null, 1))
console.log(`ESP32/out: ${version}, for ${Object.keys(chips).join(', ')}`)
