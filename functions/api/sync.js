import { containsProfanity } from "../../shared/profanity.js";

const CORS_HEADERS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
  "Access-Control-Allow-Headers": "Content-Type",
  "Cache-Control": "no-store",
};

const TOKEN_ALPHABET = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";
const VALID_ANIMALS = new Set([
  "Seal",
  "Penguin",
  "Rabbit",
  "Bird",
  "Hedgehog",
  "Cat",
  "Fennec-Fox",
  "Otter",
  "Polar-Bear",
  "Shiba",
  "Leopard",
  "Panda",
  "Husky",
  "Red-Panda",
  "Capybara",
  // Gacha-exclusive cute animals (Classic Critters)
  "Axolotl",
  "Corgi",
  "Quokka",
  "Tanuki",
  "Sea-Bunny",
  "Baby-Dragon",
  // Gacha-exclusive cute animals (Winter Holiday December Recurring Series)
  "Reindeer",
  "Snow-Owl",
  "Ginger-Bear",
  "Festive-Cat",
  "Arctic-Fox",
  "Snow-Bunny",
  // Gacha-exclusive cute animals (New Year January Recurring Series)
  "Snow-Monkey",
  "Lucky-Magpie",
  "Hanbok-Tiger",
  "Red-Crane",
  "Lucky-Lamb",
  "Golden-Lion",
]);

const VALID_GACHA_SERIES = new Set([
  "classic_critters",
  "winter_holiday_2026",
  "new_year_january",
]);

const DEFAULT_GACHA_SERIES = "classic_critters";

const VALID_BACKGROUNDS = new Set([
  "classic_snow",
  "hanok_wood",
  "bamboo_meadow",
  "sakura_garden",
  "autumn_maple",
  "sunset_beach",
  "starry_midnight",
  "northern_aurora",
]);

function jsonResponse(payload, status = 200) {
  return new Response(JSON.stringify(payload), {
    status,
    headers: { ...CORS_HEADERS, "Content-Type": "application/json" },
  });
}

function generateSyncToken() {
  const bytes = new Uint8Array(16);
  crypto.getRandomValues(bytes);
  let raw = "";
  for (let i = 0; i < 16; i++) {
    raw += TOKEN_ALPHABET[bytes[i] % TOKEN_ALPHABET.length];
  }
  return `YUT-${raw.slice(0, 4)}-${raw.slice(4, 8)}-${raw.slice(8, 12)}-${raw.slice(12, 16)}`;
}

function normalizeSyncToken(input) {
  let clean = String(input || "")
    .toUpperCase()
    .replace(/[\s-]+/g, "");
  if (clean.startsWith("YUT")) {
    clean = clean.slice(3);
  }
  if (clean.length !== 16) return "";
  for (let i = 0; i < clean.length; i++) {
    if (!TOKEN_ALPHABET.includes(clean[i])) return "";
  }
  return `YUT-${clean.slice(0, 4)}-${clean.slice(4, 8)}-${clean.slice(8, 12)}-${clean.slice(12, 16)}`;
}

async function sha256Hex(value) {
  const bytes = new TextEncoder().encode(value);
  const digest = await crypto.subtle.digest("SHA-256", bytes);
  return Array.from(new Uint8Array(digest))
    .map((b) => b.toString(16).padStart(2, "0"))
    .join("");
}

function sanitizeFirstName(raw) {
  const trimmed = String(raw || "").trim();
  if (!trimmed || trimmed.includes("@")) return "";
  const legacyPlayerMatch = trimmed.match(/^Player\s+(\d{1,6})$/i);
  if (legacyPlayerMatch) {
    return "";
  }
  const autoPlayerMatch = trimmed.match(/^Player\d{4,6}$/i);
  if (autoPlayerMatch) {
    return "";
  }
  const firstWord = trimmed.split(/\s+/)[0] || "";
  const cleaned = firstWord.replace(/[^\p{L}\p{N}_'-]/gu, "").slice(0, 16);
  if (!cleaned || containsProfanity(trimmed) || containsProfanity(cleaned)) {
    return "";
  }
  return cleaned;
}

async function sanitizePlayerId(raw) {
  const trimmed = String(raw || "").trim().slice(0, 80);
  if (!trimmed) {
    const bytes = new Uint8Array(6);
    crypto.getRandomValues(bytes);
    const hex = Array.from(bytes)
      .map((b) => b.toString(16).padStart(2, "0"))
      .join("");
    return `guest_${Date.now()}_${hex}`;
  }
  if (trimmed.includes("@")) {
    const hex = (await sha256Hex(trimmed.toLowerCase())).slice(0, 16);
    return `anon_${hex}`;
  }
  return trimmed;
}

function sanitizeNonNegInt(val, maxVal = 1000000) {
  const n = parseInt(val ?? 0, 10);
  if (Number.isNaN(n) || n < 0) return 0;
  return Math.min(n, maxVal);
}

function parseUnlockedAnimals(raw) {
  const set = new Set(["Seal", "Penguin"]);
  for (const part of String(raw || "").split(/\s+/)) {
    if (VALID_ANIMALS.has(part)) set.add(part);
  }
  return set;
}

function sanitizeSelectedAnimals(raw, unlockedSet) {
  const parts = String(raw || "")
    .trim()
    .split(/\s+/)
    .filter((a) => VALID_ANIMALS.has(a) && unlockedSet.has(a));
  if (parts.length >= 2) {
    return `${parts[0]} ${parts[1]}`;
  }
  if (parts.length === 1) {
    const second = parts[0] === "Seal" ? "Penguin" : "Seal";
    return `${parts[0]} ${second}`;
  }
  return "Seal Penguin";
}

function parseUnlockedBackgrounds(raw) {
  const set = new Set(["classic_snow"]);
  for (const part of String(raw || "").split(/\s+/)) {
    if (VALID_BACKGROUNDS.has(part)) set.add(part);
  }
  return set;
}

function sanitizeSelectedBackground(raw, unlockedSet) {
  const clean = String(raw || "").trim();
  if (VALID_BACKGROUNDS.has(clean) && unlockedSet.has(clean)) {
    return clean;
  }
  return "classic_snow";
}

function parseGachaSeriesState(raw, legacyPity = 0, legacyTotalPulls = 0) {
  let obj = {};
  if (typeof raw === "string" && raw.trim()) {
    try {
      const parsed = JSON.parse(raw);
      if (parsed && typeof parsed === "object" && !Array.isArray(parsed)) {
        obj = parsed;
      }
    } catch (_) {}
  } else if (raw && typeof raw === "object" && !Array.isArray(raw)) {
    obj = raw;
  }

  const out = {};
  for (const seriesId of VALID_GACHA_SERIES) {
    const entry = obj[seriesId];
    if (entry && typeof entry === "object") {
      out[seriesId] = {
        pity: sanitizeNonNegInt(entry.pity, 99),
        totalPulls: sanitizeNonNegInt(entry.totalPulls),
      };
    }
  }

  // Backward compatibility: seed default series from legacy flat columns when missing
  if (!out[DEFAULT_GACHA_SERIES]) {
    const p = sanitizeNonNegInt(legacyPity, 99);
    const t = sanitizeNonNegInt(legacyTotalPulls);
    if (p > 0 || t > 0) {
      out[DEFAULT_GACHA_SERIES] = { pity: p, totalPulls: t };
    }
  }
  return out;
}

function mergeGachaSeriesState(dbState, localState, coinsSpent) {
  const merged = {};
  for (const seriesId of VALID_GACHA_SERIES) {
    const dbEntry = dbState[seriesId] || { pity: 0, totalPulls: 0 };
    const localEntry = localState[seriesId] || { pity: 0, totalPulls: 0 };
    if (
      dbEntry.pity === 0 &&
      dbEntry.totalPulls === 0 &&
      localEntry.pity === 0 &&
      localEntry.totalPulls === 0
    ) {
      continue;
    }

    const totalPulls = Math.max(dbEntry.totalPulls, localEntry.totalPulls);
    let pity = dbEntry.pity;
    if (localEntry.totalPulls > dbEntry.totalPulls) {
      pity = localEntry.pity;
    } else if (localEntry.totalPulls === dbEntry.totalPulls) {
      pity = coinsSpent
        ? localEntry.pity
        : Math.max(dbEntry.pity, localEntry.pity);
    }
    merged[seriesId] = { pity, totalPulls };
  }
  return merged;
}

function serializeProfile(row) {
  const gachaSeriesState = parseGachaSeriesState(
    row.gacha_series_state,
    row.gacha_pity ?? 0,
    row.gacha_total_pulls ?? 0
  );
  const classicState = gachaSeriesState[DEFAULT_GACHA_SERIES] || {
    pity: row.gacha_pity ?? 0,
    totalPulls: row.gacha_total_pulls ?? 0,
  };
  return {
    playerId: row.player_id,
    displayName: row.display_name || "",
    coins: row.coins ?? 0,
    unlockedAnimals: row.unlocked_animals || "Seal Penguin",
    selectedAnimals: row.selected_animals || "Seal Penguin",
    unlockedBackgrounds: row.unlocked_backgrounds || "classic_snow",
    selectedBackground: row.selected_background || "classic_snow",
    gachaPity: classicState.pity,
    gachaTotalPulls: classicState.totalPulls,
    gachaSeriesState,
    games: row.games ?? 0,
    wins: row.wins ?? 0,
    losses: row.losses ?? 0,
    onlineGames: row.online_games ?? 0,
    onlineWins: row.online_wins ?? 0,
    onlineLosses: row.online_losses ?? 0,
    aiHardWins: row.ai_hard_wins ?? 0,
    currentStreak: row.current_streak ?? 0,
    bestStreak: row.best_streak ?? 0,
    updatedAt: row.updated_at ?? 0,
  };
}

async function ensureSyncProfilesTable(db) {
  await db
    .prepare(
      `CREATE TABLE IF NOT EXISTS sync_profiles (
        token_hash TEXT PRIMARY KEY,
        player_id TEXT NOT NULL,
        display_name TEXT DEFAULT '',
        coins INTEGER DEFAULT 0,
        unlocked_animals TEXT DEFAULT 'Seal Penguin',
        selected_animals TEXT DEFAULT 'Seal Penguin',
        unlocked_backgrounds TEXT DEFAULT 'classic_snow',
        selected_background TEXT DEFAULT 'classic_snow',
        gacha_pity INTEGER DEFAULT 0,
        gacha_total_pulls INTEGER DEFAULT 0,
        gacha_series_state TEXT DEFAULT '{}',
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
      )`
    )
    .run();

  // Safely migrate existing production tables that predate board backgrounds & multi-series gacha
  const info = await db.prepare("PRAGMA table_info(sync_profiles)").all();
  const existingCols = new Set((info.results || []).map((c) => c.name));
  const migrations = [
    ["unlocked_backgrounds", "TEXT DEFAULT 'classic_snow'"],
    ["selected_background", "TEXT DEFAULT 'classic_snow'"],
    ["gacha_pity", "INTEGER DEFAULT 0"],
    ["gacha_total_pulls", "INTEGER DEFAULT 0"],
    ["gacha_series_state", "TEXT DEFAULT '{}'"],
  ];
  for (const [col, def] of migrations) {
    if (!existingCols.has(col)) {
      try {
        await db
          .prepare(`ALTER TABLE sync_profiles ADD COLUMN ${col} ${def}`)
          .run();
      } catch (_) {
        // Ignore race condition if another isolate migrated simultaneously
      }
    }
  }
}

export async function onRequest(context) {
  const { request, env } = context;
  const url = new URL(request.url);
  const action = url.searchParams.get("action") || "";

  if (request.method === "OPTIONS") {
    return new Response(null, { headers: CORS_HEADERS });
  }

  if (request.method !== "POST") {
    return jsonResponse({ error: "Method not allowed" }, 405);
  }

  const db = env.DB;
  if (!db) {
    return jsonResponse({ error: "Database unavailable" }, 500);
  }

  try {
    await ensureSyncProfilesTable(db);
    const body = await request.json();

    if (action === "create") {
      const playerId = await sanitizePlayerId(body.playerId);
      const displayName = sanitizeFirstName(body.displayName);
      const coins = sanitizeNonNegInt(body.coins);
      const unlockedSet = parseUnlockedAnimals(body.unlockedAnimals);
      const unlockedAnimals = Array.from(unlockedSet).join(" ");
      const selectedAnimals = sanitizeSelectedAnimals(body.selectedAnimals, unlockedSet);
      const unlockedBgSet = parseUnlockedBackgrounds(body.unlockedBackgrounds);
      const unlockedBackgrounds = Array.from(unlockedBgSet).join(" ");
      const selectedBackground = sanitizeSelectedBackground(body.selectedBackground, unlockedBgSet);
      const gachaSeriesObj = parseGachaSeriesState(
        body.gachaSeriesState,
        body.gachaPity,
        body.gachaTotalPulls
      );
      const classicGacha = gachaSeriesObj[DEFAULT_GACHA_SERIES] || {
        pity: 0,
        totalPulls: 0,
      };
      const gachaPity = classicGacha.pity;
      const gachaTotalPulls = classicGacha.totalPulls;
      const gachaSeriesStateJson = JSON.stringify(gachaSeriesObj);
      const games = sanitizeNonNegInt(body.games);
      const wins = sanitizeNonNegInt(body.wins);
      const losses = sanitizeNonNegInt(body.losses);
      const onlineGames = sanitizeNonNegInt(body.onlineGames);
      const onlineWins = sanitizeNonNegInt(body.onlineWins);
      const onlineLosses = sanitizeNonNegInt(body.onlineLosses);
      const aiHardWins = sanitizeNonNegInt(body.aiHardWins);
      const currentStreak = sanitizeNonNegInt(body.currentStreak);
      const bestStreak = Math.max(currentStreak, sanitizeNonNegInt(body.bestStreak));
      const now = Date.now();

      let token = "";
      let tokenHash = "";
      for (let attempt = 0; attempt < 5; attempt++) {
        token = generateSyncToken();
        tokenHash = await sha256Hex(token);
        const existing = await db
          .prepare("SELECT token_hash FROM sync_profiles WHERE token_hash = ?")
          .bind(tokenHash)
          .first();
        if (!existing) break;
      }

      await db
        .prepare(
          `INSERT INTO sync_profiles (
            token_hash, player_id, display_name, coins, unlocked_animals, selected_animals,
            unlocked_backgrounds, selected_background, gacha_pity, gacha_total_pulls, gacha_series_state,
            games, wins, losses, online_games, online_wins, online_losses,
            ai_hard_wins, current_streak, best_streak, updated_at
          ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`
        )
        .bind(
          tokenHash,
          playerId,
          displayName,
          coins,
          unlockedAnimals,
          selectedAnimals,
          unlockedBackgrounds,
          selectedBackground,
          gachaPity,
          gachaTotalPulls,
          gachaSeriesStateJson,
          games,
          wins,
          losses,
          onlineGames,
          onlineWins,
          onlineLosses,
          aiHardWins,
          currentStreak,
          bestStreak,
          now
        )
        .run();

      const created = await db
        .prepare("SELECT * FROM sync_profiles WHERE token_hash = ?")
        .bind(tokenHash)
        .first();

      return jsonResponse({
        success: true,
        token,
        profile: serializeProfile(created),
      });
    }

    const normalizedToken = normalizeSyncToken(body.token);
    if (!normalizedToken) {
      return jsonResponse(
        { error: "Invalid sync key format. Expected YUT-XXXX-XXXX-XXXX-XXXX." },
        400
      );
    }
    const tokenHash = await sha256Hex(normalizedToken);

    if (action === "delete") {
      await db
        .prepare("DELETE FROM sync_profiles WHERE token_hash = ?")
        .bind(tokenHash)
        .run();
      return jsonResponse({ success: true });
    }

    if (action === "link" || action === "sync") {
      const existing = await db
        .prepare("SELECT * FROM sync_profiles WHERE token_hash = ?")
        .bind(tokenHash)
        .first();

      if (!existing) {
        return jsonResponse(
          {
            error: "Sync key not found. Check the key or generate a new one.",
            code: "not_found",
          },
          404
        );
      }

      const localDisplayName = sanitizeFirstName(body.displayName);
      const localCoins = sanitizeNonNegInt(body.coins);
      const localUnlocked = parseUnlockedAnimals(body.unlockedAnimals);
      const localUnlockedBg = parseUnlockedBackgrounds(body.unlockedBackgrounds);
      const localGachaSeriesState = parseGachaSeriesState(
        body.gachaSeriesState,
        body.gachaPity,
        body.gachaTotalPulls
      );
      const localGames = sanitizeNonNegInt(body.games);
      const localWins = sanitizeNonNegInt(body.wins);
      const localLosses = sanitizeNonNegInt(body.losses);
      const localOnlineGames = sanitizeNonNegInt(body.onlineGames);
      const localOnlineWins = sanitizeNonNegInt(body.onlineWins);
      const localOnlineLosses = sanitizeNonNegInt(body.onlineLosses);
      const localAiHardWins = sanitizeNonNegInt(body.aiHardWins);
      const localCurrentStreak = sanitizeNonNegInt(body.currentStreak);
      const localBestStreak = sanitizeNonNegInt(body.bestStreak);

      const dbUnlocked = parseUnlockedAnimals(existing.unlocked_animals);
      const mergedUnlockedSet = new Set([...dbUnlocked, ...localUnlocked]);
      const mergedUnlocked = Array.from(mergedUnlockedSet).join(" ");

      const dbUnlockedBg = parseUnlockedBackgrounds(existing.unlocked_backgrounds);
      const mergedUnlockedBgSet = new Set([...dbUnlockedBg, ...localUnlockedBg]);
      const mergedUnlockedBg = Array.from(mergedUnlockedBgSet).join(" ");

      const coinsSpent = Boolean(body.coinsSpent);
      const preferLocalProfile = Boolean(body.preferLocalProfile);
      const matchFinished = Boolean(body.matchFinished);

      const mergedCoins = coinsSpent
        ? localCoins
        : Math.max(existing.coins || 0, localCoins);
      const mergedGames = Math.max(existing.games || 0, localGames);
      const mergedWins = Math.max(existing.wins || 0, localWins);
      const mergedLosses = Math.max(existing.losses || 0, localLosses);
      const mergedOnlineGames = Math.max(existing.online_games || 0, localOnlineGames);
      const mergedOnlineWins = Math.max(existing.online_wins || 0, localOnlineWins);
      const mergedOnlineLosses = Math.max(existing.online_losses || 0, localOnlineLosses);
      const mergedAiHardWins = Math.max(existing.ai_hard_wins || 0, localAiHardWins);
      const mergedBestStreak = Math.max(
        existing.best_streak || 0,
        localBestStreak,
        localCurrentStreak
      );

      const dbGachaSeriesState = parseGachaSeriesState(
        existing.gacha_series_state,
        existing.gacha_pity || 0,
        existing.gacha_total_pulls || 0
      );
      const mergedGachaSeriesObj = mergeGachaSeriesState(
        dbGachaSeriesState,
        localGachaSeriesState,
        coinsSpent
      );
      const mergedClassic = mergedGachaSeriesObj[DEFAULT_GACHA_SERIES] || {
        pity: 0,
        totalPulls: 0,
      };
      const mergedGachaPity = mergedClassic.pity;
      const mergedGachaTotalPulls = mergedClassic.totalPulls;
      const mergedGachaSeriesJson = JSON.stringify(mergedGachaSeriesObj);

      let mergedCurrentStreak = existing.current_streak || 0;
      if (matchFinished) {
        mergedCurrentStreak = localCurrentStreak;
      } else if (action === "link") {
        mergedCurrentStreak =
          localGames === 0 && localOnlineGames === 0
            ? existing.current_streak || 0
            : Math.max(existing.current_streak || 0, localCurrentStreak);
      } else {
        mergedCurrentStreak = existing.current_streak || 0;
      }

      const mergedDisplayName = preferLocalProfile
        ? localDisplayName || existing.display_name || ""
        : existing.display_name || localDisplayName || "";

      const rawSelected = preferLocalProfile
        ? body.selectedAnimals || existing.selected_animals
        : existing.selected_animals || body.selectedAnimals;
      const mergedSelectedAnimals = sanitizeSelectedAnimals(
        rawSelected,
        mergedUnlockedSet
      );

      const rawSelectedBg = preferLocalProfile
        ? body.selectedBackground || existing.selected_background
        : existing.selected_background || body.selectedBackground;
      const mergedSelectedBackground = sanitizeSelectedBackground(
        rawSelectedBg,
        mergedUnlockedBgSet
      );

      const now = Date.now();
      await db
        .prepare(
          `UPDATE sync_profiles
           SET display_name = ?, coins = ?, unlocked_animals = ?, selected_animals = ?,
               unlocked_backgrounds = ?, selected_background = ?, gacha_pity = ?, gacha_total_pulls = ?,
               gacha_series_state = ?,
               games = ?, wins = ?, losses = ?, online_games = ?, online_wins = ?, online_losses = ?,
               ai_hard_wins = ?, current_streak = ?, best_streak = ?, updated_at = ?
           WHERE token_hash = ?`
        )
        .bind(
          mergedDisplayName,
          mergedCoins,
          mergedUnlocked,
          mergedSelectedAnimals,
          mergedUnlockedBg,
          mergedSelectedBackground,
          mergedGachaPity,
          mergedGachaTotalPulls,
          mergedGachaSeriesJson,
          mergedGames,
          mergedWins,
          mergedLosses,
          mergedOnlineGames,
          mergedOnlineWins,
          mergedOnlineLosses,
          mergedAiHardWins,
          mergedCurrentStreak,
          mergedBestStreak,
          now,
          tokenHash
        )
        .run();

      const updated = await db
        .prepare("SELECT * FROM sync_profiles WHERE token_hash = ?")
        .bind(tokenHash)
        .first();

      return jsonResponse({
        success: true,
        token: normalizedToken,
        profile: serializeProfile(updated),
      });
    }

    return jsonResponse({ error: "Invalid action" }, 400);
  } catch (err) {
    return jsonResponse({ error: err.message }, 500);
  }
}
