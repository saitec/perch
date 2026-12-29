// SPDX-License-Identifier: GPL-3.0-or-later
//
//  A real browser and the real Mac app. Phone/together.sh runs it with the
//  link the Mac copied: node together.js <link> <folder for pictures>

import { createRequire } from 'node:module'
const { chromium } = createRequire(import.meta.url)('playwright')
const [link, folder] = process.argv.slice(2), browser = await chromium.launch(), page = await browser.newPage({ viewport: { width: 393, height: 852 }, deviceScaleFactor: 2 })
let failed = 0, stuck = 0
async function prove(words, work) { try { await work(); console.log('✓', words) } catch (error) { failed = 1; console.log('✗', words, error.message.split('\n').slice(0, 12).join(' | ')); await shot(`stuck-${++stuck}`) } }
const shot = name => page.screenshot({ path: `${folder}/web-${name}.png` })
const says = (words, timeout = 30000) => page.locator('#say', { hasText: words }).waitFor({ timeout })
async function ask(words) { await page.getByLabel('Ask your Mac').fill(words); await page.keyboard.press('Enter') }

// A Mac that does everything at once and has no graphics chip needs a while for the first picture.
await prove('a browser is let in', async () => { await page.goto(link); await page.getByRole('button', { name: 'Yes' }).click({ timeout: 60000 }); await page.locator('#ask').waitFor({ timeout: 30000 }) })
await prove('it asks the Mac', async () => { await ask('what’s 6 times 7?'); await says('42') })
await prove('it comes back by itself', async () => { await page.reload(); await page.locator('#ask').waitFor({ timeout: 30000 }) })
await prove('it starts a job', async () => { await ask('please leave a mess'); await says('Your report is ready'); await shot('mess') })
await prove('it cleans up after the job', async () => { await page.getByRole('button', { name: 'Delete' }).click(); await page.getByRole('button', { name: 'Undo' }).waitFor({ timeout: 10000 }) })
await prove('and takes that back', async () => { await page.getByRole('button', { name: 'Undo' }).click(); await page.getByRole('button', { name: 'Delete' }).waitFor({ timeout: 10000 }) })
await prove('it closes the windows a job opened', async () => {
  await ask('please open the page https://example.com/')
  await says('Page is open')
  await page.getByRole('button', { name: 'Close' }).waitFor({ timeout: 15000 })
  await shot('windows')
  await page.getByRole('button', { name: 'Close' }).click()
  await page.getByRole('button', { name: 'Close' }).waitFor({ state: 'detached', timeout: 20000 })
})
await prove('it sees the screen', async () => { await page.getByRole('button', { name: 'See your Mac' }).click(); await page.locator('#view[src^=blob]').waitFor({ timeout: 20000 }); await page.waitForTimeout(1500); await shot('screen') })
await browser.close()
process.exit(failed)
