CREATE TABLE IF NOT EXISTS places (
  place_key TEXT PRIMARY KEY,
  name TEXT NOT NULL,
  neighborhood TEXT NOT NULL DEFAULT '',
  cuisine TEXT NOT NULL DEFAULT '',
  latitude REAL NOT NULL,
  longitude REAL NOT NULL,
  repeat_count INTEGER NOT NULL DEFAULT 0,
  want_to_try_count INTEGER NOT NULL DEFAULT 0,
  disliked_count INTEGER NOT NULL DEFAULT 0,
  updated_at TEXT NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_places_repeat ON places (repeat_count DESC, updated_at DESC);
CREATE INDEX IF NOT EXISTS idx_places_want_to_try ON places (want_to_try_count DESC, updated_at DESC);
CREATE INDEX IF NOT EXISTS idx_places_disliked ON places (disliked_count DESC, updated_at DESC);

CREATE TABLE IF NOT EXISTS votes (
  place_key TEXT NOT NULL,
  voter_hash TEXT NOT NULL,
  verdict TEXT NOT NULL,
  updated_at TEXT NOT NULL,
  PRIMARY KEY (place_key, voter_hash)
);

CREATE INDEX IF NOT EXISTS idx_votes_place_verdict ON votes (place_key, verdict);
