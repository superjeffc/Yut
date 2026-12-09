CREATE TABLE IF NOT EXISTS sync_profiles (
  token_hash TEXT PRIMARY KEY,
  player_id TEXT NOT NULL,
  display_name TEXT DEFAULT '',
  coins INTEGER DEFAULT 0,
  unlocked_animals TEXT DEFAULT 'Seal Penguin',
  selected_animals TEXT DEFAULT 'Seal Penguin',
  games INTEGER DEFAULT 0,
  wins INTEGER DEFAULT 0,
  losses INTEGER DEFAULT 0,
  online_games INTEGER DEFAULT 0,
  online_wins INTEGER DEFAULT 0,
  online_losses INTEGER DEFAULT 0,
  ai_hard_wins INTEGER DEFAULT 0,
  current_streak INTEGER DEFAULT 0,
  best_streak INTEGER DEFAULT 0,
  updated_at INTEGER DEFAULT 0
);

CREATE TABLE IF NOT EXISTS leaderboard_entries (
  player_id TEXT PRIMARY KEY,
  name TEXT NOT NULL,
  avatar TEXT DEFAULT 'Seal',
  rating INTEGER DEFAULT 1000,
  online_wins INTEGER DEFAULT 0,
  online_losses INTEGER DEFAULT 0,
  ai_wins INTEGER DEFAULT 0,
  ai_hard_wins INTEGER DEFAULT 0,
  total_wins INTEGER DEFAULT 0,
  best_streak INTEGER DEFAULT 0,
  updated_at INTEGER DEFAULT 0
);

CREATE TABLE IF NOT EXISTS async_games (
  code TEXT PRIMARY KEY,
  p1_id TEXT NOT NULL,
  p1_name TEXT NOT NULL,
  p1_avatar TEXT DEFAULT 'Seal',
  p2_id TEXT,
  p2_name TEXT,
  p2_avatar TEXT DEFAULT 'Penguin',
  turn INTEGER DEFAULT 0,
  version INTEGER DEFAULT 1,
  state_json TEXT NOT NULL,
  last_summary TEXT DEFAULT '',
  status TEXT DEFAULT 'waiting',
  winner_index INTEGER DEFAULT -1,
  target_score INTEGER DEFAULT 4,
  created_at INTEGER DEFAULT 0,
  updated_at INTEGER DEFAULT 0
);
