-- OTTOchat 表情市场（SQLite）。api.php 首次访问会自动建表，通常无需手动执行。
CREATE TABLE IF NOT EXISTS packs (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  uid INTEGER NOT NULL,
  author_name TEXT NOT NULL DEFAULT '',
  title TEXT NOT NULL,
  description TEXT NOT NULL DEFAULT '',
  stickers TEXT NOT NULL DEFAULT '[]',
  stickers_count INTEGER NOT NULL DEFAULT 0,
  cover TEXT NOT NULL DEFAULT '',
  published INTEGER NOT NULL DEFAULT 1,
  created_at INTEGER NOT NULL,
  updated_at INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_packs_feed ON packs(published, updated_at);
CREATE INDEX IF NOT EXISTS idx_packs_uid ON packs(uid);

CREATE TABLE IF NOT EXISTS auth_cache (
  token_hash TEXT PRIMARY KEY,
  uid INTEGER NOT NULL,
  checked_at INTEGER NOT NULL
);
