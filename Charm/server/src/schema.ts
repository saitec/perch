// SPDX-License-Identifier: GPL-3.0-or-later

import { integer, sqliteTable, text } from 'drizzle-orm/sqlite-core'

/** One sentence at most, on its way to the screen. */
export const words = sqliteTable('words', {
  id: integer('id').primaryKey({ autoIncrement: true }),
  words: text('words').notNull(),
  saidAt: integer('said_at', { mode: 'timestamp_ms' }).notNull().$defaultFn(() => new Date()),
})
