import { containsProfanity } from "../../shared/profanity.js";

const CORS_HEADERS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Methods": "GET, POST, OPTIONS",
  "Access-Control-Allow-Headers": "Content-Type",
  "Cache-Control": "no-store",
};

function sanitizeFirstName(raw) {
  const trimmed = String(raw || "").trim();
  if (!trimmed || trimmed.includes("@")) return "Player";
  // Legacy default names like "Player 1393" -> compact single token "Player1393"
  const legacyPlayerMatch = trimmed.match(/^Player\s+(\d{1,6})$/i);
  if (legacyPlayerMatch) {
    return `Player${legacyPlayerMatch[1]}`;
  }
  const firstWord = trimmed.split(/\s+/)[0] || "";
  const cleaned = firstWord.replace(/[^\p{L}\p{N}_'-]/gu, "").slice(0, 16);
  if (!cleaned || containsProfanity(trimmed) || containsProfanity(cleaned)) {
    return "Player";
  }
  return cleaned;
}

async function sanitizePlayerId(raw) {
  const trimmed = String(raw || "").trim().slice(0, 80);
  if (!trimmed) return "";
  // Never store or match raw email addresses even if sent by an outdated client
  if (trimmed.includes("@")) {
    const bytes = new TextEncoder().encode(trimmed.toLowerCase());
    const digest = await crypto.subtle.digest("SHA-256", bytes);
    const hex = Array.from(new Uint8Array(digest))
      .slice(0, 8)
      .map((b) => b.toString(16).padStart(2, "0"))
      .join("");
    return `anon_${hex}`;
  }
  return trimmed;
}

function toPublicEntry(row, requesterId = "") {
  if (!row) return null;
  return {
    name: sanitizeFirstName(row.name),
    avatar: String(row.avatar || "Seal").trim().slice(0, 24) || "Seal",
    rating: row.rating ?? 1000,
    online_wins: row.online_wins ?? 0,
    online_losses: row.online_losses ?? 0,
    ai_wins: row.ai_wins ?? 0,
    ai_hard_wins: row.ai_hard_wins ?? 0,
    total_wins: row.total_wins ?? 0,
    best_streak: row.best_streak ?? 0,
    updated_at: row.updated_at ?? 0,
    is_me: Boolean(requesterId && row.player_id === requesterId),
  };
}

async function ensureLeaderboardTable(db) {
  await db
    .prepare(
      `CREATE TABLE IF NOT EXISTS leaderboard_entries (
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
      )`
    )
    .run();
}

function computeRating(onlineWins, onlineLosses, aiWins, aiHardWins, bestStreak) {
  const base = 1000;
  const rating =
    base +
    onlineWins * 28 -
    onlineLosses * 12 +
    aiWins * 8 +
    aiHardWins * 16 +
    bestStreak * 6;
  return Math.max(800, Math.min(3500, rating));
}

export async function onRequest(context) {
  const { request, env } = context;
  const url = new URL(request.url);

  if (request.method === "OPTIONS") {
    return new Response(null, { headers: CORS_HEADERS });
  }

  const db = env.DB;
  if (!db) {
    return new Response(JSON.stringify({ error: "Database unavailable" }), {
      status: 500,
      headers: { ...CORS_HEADERS, "Content-Type": "application/json" },
    });
  }

  try {
    await ensureLeaderboardTable(db);

    if (request.method === "GET") {
      const playerId = await sanitizePlayerId(url.searchParams.get("playerId") || "");
      const limit = Math.min(50, Math.max(5, parseInt(url.searchParams.get("limit") || "25", 10)));

      const topRes = await db
        .prepare(
          `SELECT player_id, name, avatar, rating, online_wins, online_losses, ai_wins, ai_hard_wins, total_wins, best_streak, updated_at
           FROM leaderboard_entries
           ORDER BY rating DESC, total_wins DESC, updated_at DESC
           LIMIT ?`
        )
        .bind(limit)
        .all();

      const entries = (topRes.results || []).map((row) =>
        toPublicEntry(row, playerId)
      );

      let myEntry = null;
      let myRank = null;

      if (playerId) {
        const rawMyEntry = await db
          .prepare("SELECT * FROM leaderboard_entries WHERE player_id = ?")
          .bind(playerId)
          .first();

        if (rawMyEntry) {
          myEntry = toPublicEntry(rawMyEntry, playerId);
          const rankRow = await db
            .prepare(
              `SELECT COUNT(*) + 1 AS rank
               FROM leaderboard_entries
               WHERE rating > ? OR (rating = ? AND total_wins > ?)`
            )
            .bind(rawMyEntry.rating, rawMyEntry.rating, rawMyEntry.total_wins)
            .first();
          myRank = rankRow?.rank ?? null;
        }
      }

      return new Response(
        JSON.stringify({
          entries,
          myEntry,
          myRank,
        }),
        { headers: { ...CORS_HEADERS, "Content-Type": "application/json" } }
      );
    }

    if (request.method === "POST") {
      const body = await request.json();
      const playerId = await sanitizePlayerId(body.playerId || "");
      const name = sanitizeFirstName(body.name);
      const avatar = String(body.avatar || "Seal").trim().slice(0, 24) || "Seal";

      if (!playerId) {
        return new Response(JSON.stringify({ error: "playerId is required" }), {
          status: 400,
          headers: { ...CORS_HEADERS, "Content-Type": "application/json" },
        });
      }

      const existing = await db
        .prepare("SELECT * FROM leaderboard_entries WHERE player_id = ?")
        .bind(playerId)
        .first();

      const onlineWins = Math.max(existing?.online_wins || 0, parseInt(body.onlineWins || 0, 10));
      const onlineLosses = Math.max(existing?.online_losses || 0, parseInt(body.onlineLosses || 0, 10));
      const aiWins = Math.max(existing?.ai_wins || 0, parseInt(body.aiWins || 0, 10));
      const aiHardWins = Math.max(existing?.ai_hard_wins || 0, parseInt(body.aiHardWins || 0, 10));
      const bestStreak = Math.max(existing?.best_streak || 0, parseInt(body.bestStreak || 0, 10));
      const totalWins = onlineWins + aiWins;
      const rating = computeRating(onlineWins, onlineLosses, aiWins, aiHardWins, bestStreak);
      const now = Date.now();

      await db
        .prepare(
          `INSERT INTO leaderboard_entries (player_id, name, avatar, rating, online_wins, online_losses, ai_wins, ai_hard_wins, total_wins, best_streak, updated_at)
           VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
           ON CONFLICT(player_id) DO UPDATE SET
             name = excluded.name,
             avatar = excluded.avatar,
             rating = excluded.rating,
             online_wins = excluded.online_wins,
             online_losses = excluded.online_losses,
             ai_wins = excluded.ai_wins,
             ai_hard_wins = excluded.ai_hard_wins,
             total_wins = excluded.total_wins,
             best_streak = excluded.best_streak,
             updated_at = excluded.updated_at`
        )
        .bind(
          playerId,
          name,
          avatar,
          rating,
          onlineWins,
          onlineLosses,
          aiWins,
          aiHardWins,
          totalWins,
          bestStreak,
          now
        )
        .run();

      return new Response(
        JSON.stringify({ success: true, name, rating, totalWins }),
        { headers: { ...CORS_HEADERS, "Content-Type": "application/json" } }
      );
    }

    return new Response(JSON.stringify({ error: "Method not allowed" }), {
      status: 405,
      headers: { ...CORS_HEADERS, "Content-Type": "application/json" },
    });
  } catch (err) {
    return new Response(JSON.stringify({ error: err.message }), {
      status: 500,
      headers: { ...CORS_HEADERS, "Content-Type": "application/json" },
    });
  }
}
