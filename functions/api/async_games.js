import { containsProfanity } from "../../shared/profanity.js";

const CORS_HEADERS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Methods": "GET, POST, OPTIONS",
  "Access-Control-Allow-Headers": "Content-Type",
  "Cache-Control": "no-store",
};

const CODE_ALPHABET = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";

function sanitizeFirstName(raw, fallback = "Player") {
  const trimmed = String(raw || "").trim();
  if (!trimmed || trimmed.includes("@")) return fallback;
  const legacyPlayerMatch = trimmed.match(/^Player\s+(\d{1,6})$/i);
  if (legacyPlayerMatch) {
    return `Player${legacyPlayerMatch[1]}`;
  }
  const firstWord = trimmed.split(/\s+/)[0] || "";
  const cleaned = firstWord.replace(/[^\p{L}\p{N}_'-]/gu, "").slice(0, 16);
  if (!cleaned || containsProfanity(trimmed) || containsProfanity(cleaned)) {
    return fallback;
  }
  return cleaned;
}

async function sanitizePlayerId(raw) {
  const trimmed = String(raw || "").trim().slice(0, 80);
  if (!trimmed) return "";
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

function generateCode(len = 6) {
  let out = "";
  for (let i = 0; i < len; i++) {
    out += CODE_ALPHABET[Math.floor(Math.random() * CODE_ALPHABET.length)];
  }
  return out;
}

async function ensureAsyncGamesTable(db) {
  await db
    .prepare(
      `CREATE TABLE IF NOT EXISTS async_games (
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
      )`
    )
    .run();
}

function defaultState(targetScore = 4) {
  return {
    turn: 0,
    p1Pieces: [-1, -1, -1, -1],
    p2Pieces: [-1, -1, -1, -1],
    p1Values: [1, 1, 1, 1],
    p2Values: [1, 1, 1, 1],
    rollsLeft: [],
    canRoll: true,
    isGameOver: false,
    winnerIndex: -1,
    targetScore: targetScore === 3 ? 3 : 4,
  };
}

function serializeGame(row) {
  if (!row) return null;
  let state = defaultState(row.target_score || 4);
  try {
    state = JSON.parse(row.state_json);
  } catch (_) {}
  return {
    code: row.code,
    p1Id: row.p1_id,
    p1Name: sanitizeFirstName(row.p1_name, "Player"),
    p1Avatar: row.p1_avatar,
    p2Id: row.p2_id,
    p2Name: row.p2_name ? sanitizeFirstName(row.p2_name, "Player") : null,
    p2Avatar: row.p2_avatar,
    turn: row.turn,
    version: row.version,
    state,
    lastSummary: row.last_summary || "",
    status: row.status,
    winnerIndex: row.winner_index,
    targetScore: row.target_score || 4,
    createdAt: row.created_at,
    updatedAt: row.updated_at,
  };
}

export async function onRequest(context) {
  const { request, env } = context;
  const url = new URL(request.url);
  const action = url.searchParams.get("action") || "";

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
    await ensureAsyncGamesTable(db);

    if (request.method === "GET" && action === "list") {
      const playerId = await sanitizePlayerId(url.searchParams.get("playerId") || "");
      if (!playerId) {
        return new Response(JSON.stringify({ games: [] }), {
          headers: { ...CORS_HEADERS, "Content-Type": "application/json" },
        });
      }
      const res = await db
        .prepare(
          `SELECT * FROM async_games
           WHERE p1_id = ? OR p2_id = ?
           ORDER BY updated_at DESC
           LIMIT 30`
        )
        .bind(playerId, playerId)
        .all();

      return new Response(
        JSON.stringify({
          games: (res.results || []).map(serializeGame),
        }),
        { headers: { ...CORS_HEADERS, "Content-Type": "application/json" } }
      );
    }

    if (request.method === "GET" && action === "get") {
      const code = (url.searchParams.get("code") || "").trim().toUpperCase();
      if (!code) {
        return new Response(JSON.stringify({ error: "code is required" }), {
          status: 400,
          headers: { ...CORS_HEADERS, "Content-Type": "application/json" },
        });
      }
      const row = await db
        .prepare("SELECT * FROM async_games WHERE code = ?")
        .bind(code)
        .first();
      if (!row) {
        return new Response(JSON.stringify({ error: "Match not found" }), {
          status: 404,
          headers: { ...CORS_HEADERS, "Content-Type": "application/json" },
        });
      }
      return new Response(JSON.stringify({ game: serializeGame(row) }), {
        headers: { ...CORS_HEADERS, "Content-Type": "application/json" },
      });
    }

    if (request.method !== "POST") {
      return new Response(JSON.stringify({ error: "Method not allowed" }), {
        status: 405,
        headers: { ...CORS_HEADERS, "Content-Type": "application/json" },
      });
    }

    const body = await request.json();

    if (action === "create") {
      const playerId = await sanitizePlayerId(body.playerId || "");
      const name = sanitizeFirstName(body.name, "Player");
      const avatar = String(body.avatar || "Seal").trim().slice(0, 24) || "Seal";
      const targetScore = body.targetScore === 3 ? 3 : 4;

      if (!playerId) {
        return new Response(JSON.stringify({ error: "playerId is required" }), {
          status: 400,
          headers: { ...CORS_HEADERS, "Content-Type": "application/json" },
        });
      }

      let code = generateCode(6);
      for (let attempt = 0; attempt < 5; attempt++) {
        const exists = await db
          .prepare("SELECT code FROM async_games WHERE code = ?")
          .bind(code)
          .first();
        if (!exists) break;
        code = generateCode(6);
      }

      const now = Date.now();
      const state = defaultState(targetScore);
      await db
        .prepare(
          `INSERT INTO async_games (code, p1_id, p1_name, p1_avatar, turn, version, state_json, last_summary, status, winner_index, target_score, created_at, updated_at)
           VALUES (?, ?, ?, ?, 0, 1, ?, ?, 'waiting', -1, ?, ?, ?)`
        )
        .bind(
          code,
          playerId,
          name,
          avatar,
          JSON.stringify(state),
          `${name} created the match`,
          targetScore,
          now,
          now
        )
        .run();

      const created = await db
        .prepare("SELECT * FROM async_games WHERE code = ?")
        .bind(code)
        .first();

      return new Response(JSON.stringify({ game: serializeGame(created) }), {
        headers: { ...CORS_HEADERS, "Content-Type": "application/json" },
      });
    }

    if (action === "join") {
      const code = String(body.code || "").trim().toUpperCase();
      const playerId = await sanitizePlayerId(body.playerId || "");
      const name = sanitizeFirstName(body.name, "Player");
      let avatar = String(body.avatar || "Penguin").trim().slice(0, 24) || "Penguin";

      if (!code || !playerId) {
        return new Response(JSON.stringify({ error: "code and playerId are required" }), {
          status: 400,
          headers: { ...CORS_HEADERS, "Content-Type": "application/json" },
        });
      }

      const row = await db
        .prepare("SELECT * FROM async_games WHERE code = ?")
        .bind(code)
        .first();
      if (!row) {
        return new Response(JSON.stringify({ error: "Async match not found" }), {
          status: 404,
          headers: { ...CORS_HEADERS, "Content-Type": "application/json" },
        });
      }

      // Already a participant
      if (row.p1_id === playerId || row.p2_id === playerId) {
        return new Response(JSON.stringify({ game: serializeGame(row) }), {
          headers: { ...CORS_HEADERS, "Content-Type": "application/json" },
        });
      }

      if (row.p2_id) {
        return new Response(JSON.stringify({ error: "This async match already has 2 players" }), {
          status: 409,
          headers: { ...CORS_HEADERS, "Content-Type": "application/json" },
        });
      }

      if (avatar.toLowerCase() === (row.p1_avatar || "").toLowerCase()) {
        avatar = avatar.toLowerCase() === "penguin" ? "Seal" : "Penguin";
      }

      const now = Date.now();
      await db
        .prepare(
          `UPDATE async_games
           SET p2_id = ?, p2_name = ?, p2_avatar = ?, status = 'active', last_summary = ?, updated_at = ?
           WHERE code = ? AND p2_id IS NULL`
        )
        .bind(playerId, name, avatar, `${name} joined the match!`, now, code)
        .run();

      const updated = await db
        .prepare("SELECT * FROM async_games WHERE code = ?")
        .bind(code)
        .first();

      return new Response(JSON.stringify({ game: serializeGame(updated) }), {
        headers: { ...CORS_HEADERS, "Content-Type": "application/json" },
      });
    }

    if (action === "submit_turn") {
      const code = String(body.code || "").trim().toUpperCase();
      const playerId = await sanitizePlayerId(body.playerId || "");
      const expectedVersion = parseInt(body.version || "0", 10);
      const nextState = body.state;
      const summary = String(body.summary || "").trim().slice(0, 140);

      if (!code || !playerId || !nextState) {
        return new Response(JSON.stringify({ error: "Missing required fields" }), {
          status: 400,
          headers: { ...CORS_HEADERS, "Content-Type": "application/json" },
        });
      }

      const row = await db
        .prepare("SELECT * FROM async_games WHERE code = ?")
        .bind(code)
        .first();
      if (!row) {
        return new Response(JSON.stringify({ error: "Match not found" }), {
          status: 404,
          headers: { ...CORS_HEADERS, "Content-Type": "application/json" },
        });
      }

      const playerSeat = row.p1_id === playerId ? 0 : row.p2_id === playerId ? 1 : -1;
      if (playerSeat === -1) {
        return new Response(JSON.stringify({ error: "You are not a player in this match" }), {
          status: 403,
          headers: { ...CORS_HEADERS, "Content-Type": "application/json" },
        });
      }
      if (row.status === "finished") {
        return new Response(JSON.stringify({ error: "Match is already finished" }), {
          status: 409,
          headers: { ...CORS_HEADERS, "Content-Type": "application/json" },
        });
      }
      if (row.turn !== playerSeat) {
        return new Response(JSON.stringify({ error: "Not your turn" }), {
          status: 409,
          headers: { ...CORS_HEADERS, "Content-Type": "application/json" },
        });
      }
      if (expectedVersion && row.version !== expectedVersion) {
        return new Response(JSON.stringify({ error: "Match updated elsewhere; refresh and retry" }), {
          status: 409,
          headers: { ...CORS_HEADERS, "Content-Type": "application/json" },
        });
      }

      const nextTurn = nextState.turn === 1 ? 1 : 0;
      const targetScore = row.target_score === 3 ? 3 : 4;
      const p1Pieces = Array.isArray(nextState.p1Pieces) ? nextState.p1Pieces : [];
      const p2Pieces = Array.isArray(nextState.p2Pieces) ? nextState.p2Pieces : [];
      const p1Values = Array.isArray(nextState.p1Values) ? nextState.p1Values : [1, 1, 1, 1];
      const p2Values = Array.isArray(nextState.p2Values) ? nextState.p2Values : [1, 1, 1, 1];
      let p1Score = 0;
      let p2Score = 0;
      for (let i = 0; i < 4; i++) {
        if (p1Pieces[i] === 32) p1Score += Number(p1Values[i] || 1);
        if (p2Pieces[i] === 32) p2Score += Number(p2Values[i] || 1);
      }
      const hasOpponent = Boolean(row.p2_id);
      const completedWinner =
        hasOpponent && p1Score >= targetScore
          ? 0
          : hasOpponent && p2Score >= targetScore
            ? 1
            : -1;
      const isGameOver = completedWinner !== -1;
      const winnerIndex = completedWinner;
      nextState.isGameOver = isGameOver;
      nextState.winnerIndex = winnerIndex;
      nextState.endReason = isGameOver ? "completed" : null;
      const nextStatus = isGameOver ? "finished" : row.p2_id ? "active" : "waiting";
      const now = Date.now();

      await db
        .prepare(
          `UPDATE async_games
           SET turn = ?, version = version + 1, state_json = ?, last_summary = ?, status = ?, winner_index = ?, updated_at = ?
           WHERE code = ? AND version = ?`
        )
        .bind(
          nextTurn,
          JSON.stringify(nextState),
          summary || `Turn completed`,
          nextStatus,
          winnerIndex,
          now,
          code,
          row.version
        )
        .run();

      const updated = await db
        .prepare("SELECT * FROM async_games WHERE code = ?")
        .bind(code)
        .first();

      return new Response(JSON.stringify({ game: serializeGame(updated) }), {
        headers: { ...CORS_HEADERS, "Content-Type": "application/json" },
      });
    }

    if (action === "forfeit") {
      const code = String(body.code || "").trim().toUpperCase();
      const playerId = await sanitizePlayerId(body.playerId || "");
      const row = await db
        .prepare("SELECT * FROM async_games WHERE code = ?")
        .bind(code)
        .first();
      if (!row) {
        return new Response(JSON.stringify({ error: "Match not found" }), {
          status: 404,
          headers: { ...CORS_HEADERS, "Content-Type": "application/json" },
        });
      }
      const seat = row.p1_id === playerId ? 0 : row.p2_id === playerId ? 1 : -1;
      if (seat === -1) {
        return new Response(JSON.stringify({ error: "Not a participant" }), {
          status: 403,
          headers: { ...CORS_HEADERS, "Content-Type": "application/json" },
        });
      }

      const winnerIndex = -1;
      let state = defaultState(row.target_score || 4);
      try { state = JSON.parse(row.state_json); } catch (_) {}
      state.isGameOver = true;
      state.winnerIndex = -1;
      state.endReason = "resigned";

      await db
        .prepare(
          `UPDATE async_games
           SET status = 'finished', winner_index = ?, state_json = ?, last_summary = ?, version = version + 1, updated_at = ?
           WHERE code = ?`
        )
        .bind(
          winnerIndex,
          JSON.stringify(state),
          `${seat === 0 ? row.p1_name : row.p2_name || "Player"} left the match`,
          Date.now(),
          code
        )
        .run();

      const updated = await db
        .prepare("SELECT * FROM async_games WHERE code = ?")
        .bind(code)
        .first();

      return new Response(JSON.stringify({ game: serializeGame(updated) }), {
        headers: { ...CORS_HEADERS, "Content-Type": "application/json" },
      });
    }

    return new Response(JSON.stringify({ error: "Invalid action" }), {
      status: 400,
      headers: { ...CORS_HEADERS, "Content-Type": "application/json" },
    });
  } catch (err) {
    return new Response(JSON.stringify({ error: err.message }), {
      status: 500,
      headers: { ...CORS_HEADERS, "Content-Type": "application/json" },
    });
  }
}
