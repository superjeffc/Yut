import { DurableObject } from "cloudflare:workers";
import { containsProfanity } from "../../shared/profanity.js";

const MIN_CLIENT_VERSION = "4.3.0";
const TURN_TIMEOUT_MS = 40000;
const RECONNECT_GRACE_MS = 25000;
const HEARTBEAT_INTERVAL_MS = 10000;
const HEARTBEAT_STALE_MS = 22000;
const EMOTE_COOLDOWN_MS = 1200;
const FALLBACK_AVATARS = [
  "Seal",
  "Penguin",
  "Rabbit",
  "Bird",
  "Cat",
  "Otter",
  "Shiba",
  "Panda",
];

const ALLOWED_EMOTES = new Set([
  "nice_roll",
  "nooo",
  "gg",
  "lucky",
  "lets_go",
  "oops",
]);

const CORS_HEADERS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Methods": "GET, POST, OPTIONS",
  "Access-Control-Allow-Headers": "Content-Type",
};

function parseVersion(v) {
  return (v || "0.0.0").split(".").map((n) => parseInt(n, 10) || 0);
}

function isVersionOutdated(clientVer, minVer) {
  const c = parseVersion(clientVer);
  const m = parseVersion(minVer);
  for (let i = 0; i < 3; i++) {
    if (c[i] < m[i]) return true;
    if (c[i] > m[i]) return false;
  }
  return false;
}

function safeSend(ws, payload) {
  if (!ws) return false;
  try {
    ws.send(typeof payload === "string" ? payload : JSON.stringify(payload));
    return true;
  } catch (_) {
    return false;
  }
}

function generateRoomId() {
  return "room_" + Math.random().toString(36).substring(2, 10);
}

function sanitizeFirstName(raw) {
  const trimmed = String(raw || "").trim();
  if (!trimmed || trimmed.includes("@")) return "Player";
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

function sanitizePlayerId(raw) {
  const trimmed = String(raw || "").trim().slice(0, 80);
  if (!trimmed || trimmed.includes("@")) return "";
  return trimmed;
}

// ============================================================================
// Matchmaking Queue Lobby Singleton
// ============================================================================
export class YutLobby extends DurableObject {
  constructor(ctx, env) {
    super(ctx, env);
    this.queue = []; // [{ ws, playerId, name, avatar, joinedAt, lastSeen }]
    this.recentMatches = []; // timestamps of matches formed in the last 12 minutes
    this.heartbeatTimer = null;
  }

  _ensureHeartbeat() {
    if (this.heartbeatTimer) return;
    this.heartbeatTimer = setInterval(() => {
      this._pruneQueue();
      if (this.queue.length === 0) {
        clearInterval(this.heartbeatTimer);
        this.heartbeatTimer = null;
        return;
      }
      const now = Date.now();
      for (const entry of [...this.queue]) {
        if (now - entry.lastSeen > 30000) {
          try { entry.ws.close(); } catch (_) {}
          this._removeFromQueue(entry.ws);
        } else {
          safeSend(entry.ws, {
            type: "ping",
            waitingCount: this.queue.length,
            activeMatches: this._getActiveMatchesCount(),
            onlineCount: this.queue.length + this._getActiveMatchesCount() * 2,
          });
        }
      }
    }, 10000);
  }

  _pruneQueue() {
    const before = this.queue.length;
    this.queue = this.queue.filter((entry) => {
      if (!entry.ws) return false;
      // readyState 1 = OPEN (some runtimes don't expose readyState, treat undefined as open)
      if (typeof entry.ws.readyState === "number" && entry.ws.readyState !== 1) {
        return false;
      }
      return true;
    });
    const cutoff = Date.now() - 12 * 60 * 1000;
    this.recentMatches = this.recentMatches.filter((ts) => ts >= cutoff);
    if (this.queue.length !== before) {
      this._broadcastLobbyStatus();
    }
  }

  _removeFromQueue(ws) {
    const before = this.queue.length;
    this.queue = this.queue.filter((entry) => entry.ws !== ws);
    if (this.queue.length !== before) {
      this._broadcastLobbyStatus();
    }
  }

  _getActiveMatchesCount() {
    const cutoff = Date.now() - 12 * 60 * 1000;
    this.recentMatches = this.recentMatches.filter((ts) => ts >= cutoff);
    return this.recentMatches.length;
  }

  _broadcastLobbyStatus() {
    const payload = JSON.stringify({
      type: "lobby_status",
      waitingCount: this.queue.length,
      activeMatches: this._getActiveMatchesCount(),
      onlineCount: this.queue.length + this._getActiveMatchesCount() * 2,
    });
    for (const entry of this.queue) {
      safeSend(entry.ws, payload);
    }
  }

  async fetch(request) {
    const url = new URL(request.url);

    if (request.method === "OPTIONS") {
      return new Response(null, { headers: CORS_HEADERS });
    }

    // HTTP status endpoint for live lobby presence badges
    if (
      request.headers.get("Upgrade") !== "websocket" &&
      (url.searchParams.get("action") === "status" || url.pathname.endsWith("/status"))
    ) {
      this._pruneQueue();
      const waitingCount = this.queue.length;
      const activeMatches = this._getActiveMatchesCount();
      return new Response(
        JSON.stringify({
          waitingCount,
          activeMatches,
          onlineCount: waitingCount + activeMatches * 2,
          minClientVersion: MIN_CLIENT_VERSION,
        }),
        {
          headers: {
            ...CORS_HEADERS,
            "Content-Type": "application/json",
            "Cache-Control": "no-store",
          },
        }
      );
    }

    if (request.headers.get("Upgrade") !== "websocket") {
      return new Response("Expected WebSocket Upgrade", { status: 426, headers: CORS_HEADERS });
    }

    const pair = new WebSocketPair();
    const [client, server] = Object.values(pair);

    const clientVersion = url.searchParams.get("clientVersion") || "1.0.0";
    const playerId = sanitizePlayerId(url.searchParams.get("playerId")) || `anon_${Math.random().toString(36).slice(2, 10)}`;
    const name = sanitizeFirstName(url.searchParams.get("name"));
    const avatar = url.searchParams.get("avatar") || "Seal";

    server.accept();

    if (isVersionOutdated(clientVersion, MIN_CLIENT_VERSION)) {
      safeSend(server, {
        type: "outdated_client",
        minVersion: MIN_CLIENT_VERSION,
        message: `Your client version (${clientVersion}) is outdated. Please update to version ${MIN_CLIENT_VERSION} to play online.`,
      });
      server.close();
      return new Response(null, { status: 101, webSocket: client });
    }

    this._pruneQueue();

    // Remove stale duplicate socket from the same player
    for (const existing of [...this.queue]) {
      if (playerId && existing.playerId === playerId) {
        try { existing.ws.close(); } catch (_) {}
        this.queue = this.queue.filter((e) => e !== existing);
      }
    }

    // Find an eligible waiting opponent (not same player)
    const oppIndex = this.queue.findIndex(
      (entry) => entry.playerId !== playerId
    );

    if (oppIndex !== -1) {
      const p1 = this.queue.splice(oppIndex, 1)[0];
      const matchRoomId = generateRoomId();
      this.recentMatches.push(Date.now());

      const p1Sent = safeSend(p1.ws, {
        type: "matched",
        room: matchRoomId,
        playerIndex: 0,
        opponent: { name, avatar },
      });

      if (!p1Sent) {
        // Opponent socket died right before matching; enqueue current player instead
        try { p1.ws.close(); } catch (_) {}
        this._enqueuePlayer(server, { playerId, name, avatar });
      } else {
        try { p1.ws.close(); } catch (_) {}
        safeSend(server, {
          type: "matched",
          room: matchRoomId,
          playerIndex: 1,
          opponent: { name: p1.name, avatar: p1.avatar },
        });
        try { server.close(); } catch (_) {}
        this._broadcastLobbyStatus();
      }
    } else {
      this._enqueuePlayer(server, { playerId, name, avatar });
    }

    return new Response(null, {
      status: 101,
      webSocket: client,
    });
  }

  _enqueuePlayer(server, info) {
    const entry = {
      ws: server,
      playerId: info.playerId,
      name: info.name,
      avatar: info.avatar,
      joinedAt: Date.now(),
      lastSeen: Date.now(),
    };
    this.queue.push(entry);
    this._ensureHeartbeat();

    safeSend(server, {
      type: "waiting",
      waitingCount: this.queue.length,
      activeMatches: this._getActiveMatchesCount(),
      onlineCount: this.queue.length + this._getActiveMatchesCount() * 2,
    });
    this._broadcastLobbyStatus();

    server.addEventListener("message", (msg) => {
      try {
        const data = JSON.parse(msg.data);
        if (data.type === "leave") {
          this._removeFromQueue(server);
          const waitingCount = this.queue.length;
          const activeMatches = this._getActiveMatchesCount();
          safeSend(server, {
            type: "left",
            waitingCount,
            activeMatches,
            onlineCount: waitingCount + activeMatches * 2,
          });
          try { server.close(); } catch (_) {}
          return;
        }
        if (data.type === "pong" || data.type === "ping") {
          entry.lastSeen = Date.now();
          if (data.type === "ping") {
            const waitingCount = this.queue.length;
            const activeMatches = this._getActiveMatchesCount();
            safeSend(server, {
              type: "pong",
              waitingCount,
              activeMatches,
              onlineCount: waitingCount + activeMatches * 2,
            });
          }
        }
      } catch (_) {}
    });

    server.addEventListener("close", () => {
      this._removeFromQueue(server);
    });
  }
}

// ============================================================================
// Stateful Game Room Object (Quick Match + 2-4P Private Rooms + Reconnect + Timers)
// ============================================================================
export class YutGameRoom extends DurableObject {
  constructor(ctx, env) {
    super(ctx, env);
    this.maxPlayers = 2;
    this.playerCount = 2;
    this.players = [null, null];
    this.isPrivate = false;
    this.roomCode = "";
    this.matchStarted = false;
    this.moveSeq = 0;
    this.firstPlayer = 0;
    this.timeouts = [0, 0];
    this.remainingTurnMs = null;
    this.tickTimer = null;
    this.lastHeartbeatAt = Date.now();
    this.gameState = this._createInitialGameState(0, 4, 2);
  }

  _createInitialGameState(startingTurn = 0, targetScore = 4, playerCount = 2) {
    const count = Math.max(2, Math.min(4, playerCount || 2));
    const playerPieces = Array.from({ length: count }, () => [-1, -1, -1, -1]);
    const playerValues = Array.from({ length: count }, () => [1, 1, 1, 1]);
    const eliminatedPlayers = Array.from({ length: count }, () => false);
    return {
      turn: startingTurn % count,
      playerCount: count,
      maxPlayers: Math.max(count, this.maxPlayers || count),
      playerPieces,
      playerValues,
      eliminatedPlayers,
      // Backward-compatible 2P mirrors
      p1Pieces: [...playerPieces[0]],
      p2Pieces: [...playerPieces[1]],
      p1Values: [...playerValues[0]],
      p2Values: [...playerValues[1]],
      rollsLeft: [],
      canRoll: true,
      isGameOver: false,
      winnerIndex: -1,
      lastActionWasCapture: false,
      lastMove: null,
      turnDeadline: null,
      turnDurationSec: Math.round(TURN_TIMEOUT_MS / 1000),
      targetScore: targetScore === 3 ? 3 : 4,
      endReason: null,
    };
  }

  _syncLegacyMirrors() {
    const pieces = this.gameState.playerPieces || [
      [-1, -1, -1, -1],
      [-1, -1, -1, -1],
    ];
    const values = this.gameState.playerValues || [
      [1, 1, 1, 1],
      [1, 1, 1, 1],
    ];
    this.gameState.p1Pieces = pieces[0] ? [...pieces[0]] : [-1, -1, -1, -1];
    this.gameState.p2Pieces = pieces[1] ? [...pieces[1]] : [-1, -1, -1, -1];
    this.gameState.p1Values = values[0] ? [...values[0]] : [1, 1, 1, 1];
    this.gameState.p2Values = values[1] ? [...values[1]] : [1, 1, 1, 1];
  }

  _seatOfSocket(ws) {
    return this.players.findIndex((p) => p && p.ws === ws);
  }

  _resolveDistinctAvatars(list) {
    const used = new Set();
    for (let i = 0; i < list.length; i++) {
      const p = list[i];
      if (!p) continue;
      let av = String(p.avatar || "").trim();
      if (!av || used.has(av.toLowerCase())) {
        av =
          FALLBACK_AVATARS.find((cand) => !used.has(cand.toLowerCase())) ||
          FALLBACK_AVATARS[i % FALLBACK_AVATARS.length];
      }
      p.avatar = av;
      used.add(av.toLowerCase());
    }
  }

  _getProfilesSnapshot() {
    return this.players.map((p, i) => ({
      seat: i,
      name: p?.name || `Player ${i + 1}`,
      avatar: p?.avatar || FALLBACK_AVATARS[i % FALLBACK_AVATARS.length],
      connected: Boolean(p?.connected),
      eliminated: Boolean(this.gameState.eliminatedPlayers?.[i]),
    }));
  }

  _getLobbySeatsSnapshot() {
    const list = [];
    for (let i = 0; i < this.players.length; i++) {
      const p = this.players[i];
      if (p) {
        list.push({
          seat: i,
          name: p.name,
          avatar: p.avatar,
          connected: Boolean(p.connected),
        });
      }
    }
    return list;
  }

  _broadcastWaitingLobby() {
    const snapshot = this._getLobbySeatsSnapshot();
    for (let i = 0; i < this.players.length; i++) {
      const p = this.players[i];
      if (p && p.connected && p.ws) {
        safeSend(p.ws, {
          type: "waiting_for_opponent",
          assignedIndex: i,
          roomCode: this.roomCode,
          isPrivate: this.isPrivate,
          targetScore: this.gameState.targetScore,
          maxPlayers: this.maxPlayers,
          hostSeat: 0,
          players: snapshot,
        });
      }
    }
  }

  _activeRemainingCount() {
    let count = 0;
    for (let i = 0; i < this.playerCount; i++) {
      if (this.players[i] && !this.gameState.eliminatedPlayers?.[i]) {
        count++;
      }
    }
    return count;
  }

  _allActiveConnected() {
    let active = 0;
    for (let i = 0; i < this.playerCount; i++) {
      if (this.gameState.eliminatedPlayers?.[i]) continue;
      if (!this.players[i] || !this.players[i].connected) return false;
      active++;
    }
    return active >= 2;
  }

  _nextActiveTurn(fromTurn) {
    const count = Math.max(2, this.playerCount);
    for (let step = 1; step <= count; step++) {
      const cand = (fromTurn + step) % count;
      if (this.players[cand] && !this.gameState.eliminatedPlayers?.[cand]) {
        return cand;
      }
    }
    return (fromTurn + 1) % count;
  }

  _startMatch() {
    const activePlayers = this.players.filter((p) => p && p.connected);
    if (activePlayers.length < 2) return false;

    this._resolveDistinctAvatars(activePlayers);
    this.players = activePlayers;
    this.playerCount = this.players.length;
    this.matchStarted = true;
    this.firstPlayer = 0;
    this.moveSeq = 0;
    this.timeouts = Array(this.playerCount).fill(0);
    this.remainingTurnMs = null;

    const target = this.gameState.targetScore || 4;
    this.gameState = this._createInitialGameState(0, target, this.playerCount);
    this.gameState.turnDeadline = Date.now() + TURN_TIMEOUT_MS;

    const profiles = this._getProfilesSnapshot();
    for (let i = 0; i < this.playerCount; i++) {
      if (this.players[i]?.connected) {
        safeSend(this.players[i].ws, {
          type: "init",
          assignedIndex: i,
          maxPlayers: this.maxPlayers,
          playerCount: this.playerCount,
          players: profiles,
          state: this.gameState,
        });
      }
    }
    return true;
  }

  _ensureTickLoop() {
    if (this.tickTimer) return;
    this.lastHeartbeatAt = Date.now();
    this.tickTimer = setInterval(() => this._onTick(), 1000);
  }

  _stopTickLoopIfEmpty() {
    const anySeat = this.players.some((p) => p !== null);
    if (!anySeat && this.tickTimer) {
      clearInterval(this.tickTimer);
      this.tickTimer = null;
    }
  }

  _onTick() {
    const now = Date.now();

    // 1. Heartbeat pings every 10s
    if (now - this.lastHeartbeatAt >= HEARTBEAT_INTERVAL_MS) {
      this.lastHeartbeatAt = now;
      for (let i = 0; i < this.players.length; i++) {
        const p = this.players[i];
        if (p && p.connected) {
          if (now - p.lastSeen > HEARTBEAT_STALE_MS) {
            try { p.ws?.close(); } catch (_) {}
            this._handlePlayerDisconnected(i, false);
          } else {
            safeSend(p.ws, { type: "ping" });
          }
        }
      }
    }

    // 2. Turn timer enforcement during active match
    if (
      this.matchStarted &&
      !this.gameState.isGameOver &&
      this._allActiveConnected() &&
      this.gameState.turnDeadline &&
      now >= this.gameState.turnDeadline
    ) {
      const timedOutIdx = this.gameState.turn;
      this.timeouts[timedOutIdx] = (this.timeouts[timedOutIdx] || 0) + 1;

      if (this.timeouts[timedOutIdx] >= 2) {
        if (this.playerCount <= 2) {
          this.gameState.isGameOver = true;
          this.gameState.winnerIndex = -1;
          this.gameState.endReason = "timeout";
          this.gameState.turnDeadline = null;
          this.broadcast({
            type: "turn_timeout_forfeit",
            playerIndex: timedOutIdx,
            winnerIndex: -1,
            state: this.gameState,
          });
        } else {
          this._eliminatePlayer(timedOutIdx, "timeout", false, false);
        }
      } else {
        this.gameState.turn = this._nextActiveTurn(timedOutIdx);
        this.gameState.rollsLeft = [];
        this.gameState.canRoll = true;
        this.gameState.lastActionWasCapture = false;
        this.gameState.lastMove = null;
        this.gameState.turnDeadline = now + TURN_TIMEOUT_MS;
        this.broadcast({
          type: "turn_timeout",
          playerIndex: timedOutIdx,
          playerName: this.players[timedOutIdx]?.name || `Player ${timedOutIdx + 1}`,
          timeouts: this.timeouts[timedOutIdx],
          state: this.gameState,
        });
      }
    }

    this._stopTickLoopIfEmpty();
  }

  _clearGraceTimer(player) {
    if (player && player.graceTimer) {
      clearTimeout(player.graceTimer);
      player.graceTimer = null;
    }
  }

  _resetRoomForReuse() {
    for (const p of this.players) {
      this._clearGraceTimer(p);
    }
    this.maxPlayers = 2;
    this.playerCount = 2;
    this.players = [null, null];
    this.isPrivate = false;
    this.matchStarted = false;
    this.moveSeq = 0;
    this.firstPlayer = 0;
    this.timeouts = [0, 0];
    this.remainingTurnMs = null;
    this.gameState = this._createInitialGameState(0, 4, 2);
    this._stopTickLoopIfEmpty();
  }

  _eliminatePlayer(seatIndex, reason, intentional, detachSocket = true) {
    const player = this.players[seatIndex];
    if (!player) return;
    this._clearGraceTimer(player);

    if (detachSocket) {
      player.connected = false;
      player.ws = null;
    }

    if (!this.gameState.eliminatedPlayers) {
      this.gameState.eliminatedPlayers = Array(this.playerCount).fill(false);
    }
    this.gameState.eliminatedPlayers[seatIndex] = true;
    if (this.gameState.playerPieces && this.gameState.playerPieces[seatIndex]) {
      this.gameState.playerPieces[seatIndex] = [-1, -1, -1, -1];
      this.gameState.playerValues[seatIndex] = [1, 1, 1, 1];
      this._syncLegacyMirrors();
    }

    const remaining = this._activeRemainingCount();
    if (this.playerCount <= 2 || remaining <= 1) {
      this.gameState.isGameOver = true;
      this.gameState.winnerIndex = -1;
      this.gameState.endReason = reason;
      this.gameState.turnDeadline = null;
      if (reason === "timeout") {
        this.broadcast({
          type: "turn_timeout_forfeit",
          playerIndex: seatIndex,
          winnerIndex: -1,
          state: this.gameState,
        });
      } else {
        this.broadcast({
          type: "opponent_disconnected",
          playerIndex: seatIndex,
          playerName: player.name,
          intentional,
          endReason: reason,
          state: this.gameState,
        });
      }
      return;
    }

    // 3-4P match continues with remaining active players!
    if (this.gameState.turn === seatIndex) {
      this.gameState.turn = this._nextActiveTurn(seatIndex);
      this.gameState.rollsLeft = [];
      this.gameState.canRoll = true;
      this.gameState.lastActionWasCapture = false;
      this.gameState.lastMove = null;
    }
    this.gameState.turnDeadline = this._allActiveConnected()
      ? Date.now() + TURN_TIMEOUT_MS
      : null;

    this.broadcast({
      type: "player_eliminated",
      playerIndex: seatIndex,
      playerName: player.name,
      reason,
      state: this.gameState,
    });
  }

  _handlePlayerDisconnected(seatIndex, intentionalForfeit) {
    const player = this.players[seatIndex];
    if (!player) return;

    // Before match starts in waiting lobby -> vacate seat and promote host if needed
    if (!this.matchStarted) {
      this._clearGraceTimer(player);
      this.players[seatIndex] = null;
      // Compact waiting seats so seat 0 is always an active host if anyone remains
      const remaining = this.players.filter((p) => p !== null);
      this.players = Array.from(
        { length: this.maxPlayers },
        (_, i) => remaining[i] || null
      );
      if (remaining.length > 0) {
        this._broadcastWaitingLobby();
      }
      this._stopTickLoopIfEmpty();
      return;
    }

    // If game is already over -> mark disconnected & notify rematch listeners
    if (this.gameState.isGameOver) {
      this._clearGraceTimer(player);
      player.connected = false;
      player.ws = null;
      player.rematchRequested = false;
      this.broadcast({
        type: "opponent_left",
        playerIndex: seatIndex,
        playerName: player.name,
      });
      // Clean up room if nobody is connected anymore so 4-digit codes can be reused cleanly
      if (!this.players.some((p) => p && p.connected)) {
        this._resetRoomForReuse();
        return;
      }
      this._stopTickLoopIfEmpty();
      return;
    }

    // Already eliminated player closing their tab -> just detach cleanly
    if (this.gameState.eliminatedPlayers?.[seatIndex]) {
      this._clearGraceTimer(player);
      player.connected = false;
      player.ws = null;
      this._stopTickLoopIfEmpty();
      return;
    }

    // Intentional forfeit mid-match
    if (intentionalForfeit) {
      this._eliminatePlayer(seatIndex, "forfeit", true, true);
      if (this.playerCount <= 2) {
        this.players[seatIndex] = null;
      }
      if (this.gameState.isGameOver && !this.players.some((p) => p && p.connected)) {
        this._resetRoomForReuse();
        return;
      }
      this._stopTickLoopIfEmpty();
      return;
    }

    // Unexpected mid-game disconnect -> enter 25-second reconnect grace period
    if (!player.connected) return;
    player.connected = false;
    player.ws = null;
    player.disconnectedAt = Date.now();
    // Pause turn deadline while reconnecting so they aren't double-penalized
    if (this.gameState.turnDeadline) {
      this.remainingTurnMs = Math.max(
        5000,
        this.gameState.turnDeadline - Date.now()
      );
    } else if (!this.remainingTurnMs) {
      this.remainingTurnMs = TURN_TIMEOUT_MS;
    }
    this.gameState.turnDeadline = null;

    this.broadcast({
      type: "opponent_reconnecting",
      playerIndex: seatIndex,
      playerName: player.name,
      graceSeconds: Math.round(RECONNECT_GRACE_MS / 1000),
    });

    this._clearGraceTimer(player);
    player.graceTimer = setTimeout(() => {
      const current = this.players[seatIndex];
      if (current && !current.connected && !this.gameState.isGameOver) {
        this._eliminatePlayer(seatIndex, "disconnect_timeout", false, true);
        if (this.playerCount <= 2) {
          this.players[seatIndex] = null;
        }
        if (this.gameState.isGameOver && !this.players.some((p) => p && p.connected)) {
          this._resetRoomForReuse();
          return;
        }
        this._stopTickLoopIfEmpty();
      }
    }, RECONNECT_GRACE_MS);
  }

  async fetch(request) {
    const url = new URL(request.url);

    if (request.method === "OPTIONS") {
      return new Response(null, { headers: CORS_HEADERS });
    }

    if (this.gameState.isGameOver && !this.players.some((p) => p && p.connected)) {
      this._resetRoomForReuse();
    }

    // HTTP room status check for validating private room codes
    if (
      request.headers.get("Upgrade") !== "websocket" &&
      url.searchParams.get("action") === "status"
    ) {
      const occupied = this.players.filter((p) => p !== null).length;
      return new Response(
        JSON.stringify({
          exists: occupied > 0,
          playerCount: occupied,
          maxPlayers: this.maxPlayers,
          isFull: occupied >= this.maxPlayers || this.matchStarted,
          isPrivate: this.isPrivate,
          isGameOver: this.gameState.isGameOver,
          hostName: this.players[0]?.name || null,
          targetScore: this.gameState.targetScore,
        }),
        {
          headers: {
            ...CORS_HEADERS,
            "Content-Type": "application/json",
            "Cache-Control": "no-store",
          },
        }
      );
    }

    if (request.headers.get("Upgrade") !== "websocket") {
      return new Response("Expected WebSocket Upgrade", { status: 426, headers: CORS_HEADERS });
    }

    const pair = new WebSocketPair();
    const [client, server] = Object.values(pair);

    const clientVersion = url.searchParams.get("clientVersion") || "1.0.0";
    const roomParam = url.searchParams.get("room") || "";
    const mode = url.searchParams.get("mode") || "quick";
    const rawPlayerIndex = url.searchParams.get("playerIndex") || "auto";
    const playerId = sanitizePlayerId(url.searchParams.get("playerId"));
    const name = sanitizeFirstName(url.searchParams.get("name"));
    const avatar = url.searchParams.get("avatar") || "Seal";
    const targetScoreParam = parseInt(url.searchParams.get("targetScore") || "4", 10);
    const maxPlayersParam = parseInt(url.searchParams.get("maxPlayers") || "0", 10);

    server.accept();

    if (isVersionOutdated(clientVersion, MIN_CLIENT_VERSION)) {
      safeSend(server, {
        type: "outdated_client",
        minVersion: MIN_CLIENT_VERSION,
        message: `Your client version (${clientVersion}) is outdated. Please update to version ${MIN_CLIENT_VERSION} to play online.`,
      });
      server.close();
      return new Response(null, { status: 101, webSocket: client });
    }

    if (roomParam) this.roomCode = roomParam;
    if (mode === "private") this.isPrivate = true;

    // Configure room capacity when the first player creates/enters an empty room
    const occupiedBefore = this.players.filter((p) => p !== null).length;
    if (!this.matchStarted && occupiedBefore === 0) {
      const cap =
        maxPlayersParam >= 2 && maxPlayersParam <= 4 ? maxPlayersParam : 2;
      this.maxPlayers = cap;
      this.playerCount = cap;
      this.players = Array(cap).fill(null);
      this.timeouts = Array(cap).fill(0);
      this.gameState = this._createInitialGameState(
        0,
        targetScoreParam === 3 ? 3 : 4,
        cap
      );
    }

    // Determine seat (supports reconnect by playerId AND auto-seating for 2-4P private rooms)
    let seat = -1;
    let isReconnect = false;

    if (playerId) {
      for (let i = 0; i < this.players.length; i++) {
        if (this.players[i] && this.players[i].playerId === playerId) {
          seat = i;
          isReconnect = true;
          break;
        }
      }
    }

    if (seat === -1) {
      if (this.matchStarted) {
        safeSend(server, {
          type: "room_full",
          message: "This match has already started.",
        });
        server.close();
        return new Response(null, { status: 101, webSocket: client });
      }

      if (rawPlayerIndex === "auto") {
        seat = this.players.findIndex((p) => p === null);
        if (seat === -1) {
          safeSend(server, {
            type: "room_full",
            message: "This room is already full.",
          });
          server.close();
          return new Response(null, { status: 101, webSocket: client });
        }
      } else {
        const parsed = parseInt(rawPlayerIndex, 10);
        const preferred =
          !Number.isNaN(parsed) && parsed >= 0 && parsed < this.maxPlayers
            ? parsed
            : 0;
        if (this.players[preferred] && this.players[preferred].playerId === playerId) {
          seat = preferred;
          isReconnect = true;
        } else if (!this.players[preferred]) {
          seat = preferred;
        } else {
          seat = this.players.findIndex((p) => p === null);
          if (seat === -1) {
            safeSend(server, {
              type: "room_full",
              message: "This room is already full.",
            });
            server.close();
            return new Response(null, { status: 101, webSocket: client });
          }
        }
      }
    }

    // Set targetScore only before match starts when host creates the room
    if (!this.matchStarted && seat === 0 && (targetScoreParam === 3 || targetScoreParam === 4)) {
      this.gameState.targetScore = targetScoreParam;
    }

    if (isReconnect && this.players[seat]) {
      const existing = this.players[seat];
      this._clearGraceTimer(existing);
      try {
        if (existing.ws && existing.ws !== server) existing.ws.close();
      } catch (_) {}
      existing.ws = server;
      existing.connected = true;
      existing.disconnectedAt = null;
      existing.lastSeen = Date.now();
      if (
        this.matchStarted &&
        !this.gameState.isGameOver &&
        this._allActiveConnected()
      ) {
        const resumeMs = this.remainingTurnMs || TURN_TIMEOUT_MS;
        this.gameState.turnDeadline = Date.now() + resumeMs;
        this.remainingTurnMs = null;
      }
    } else {
      this.players[seat] = {
        ws: server,
        playerId: playerId || `seat_${seat}_${Date.now()}`,
        name,
        avatar,
        lastSeen: Date.now(),
        connected: true,
        disconnectedAt: null,
        graceTimer: null,
        lastEmoteAt: 0,
        rematchRequested: false,
      };
    }

    this._ensureTickLoop();

    // Send appropriate handshake
    if (this.matchStarted) {
      const profiles = this._getProfilesSnapshot();
      safeSend(server, {
        type: "init",
        assignedIndex: seat,
        isReconnect: true,
        maxPlayers: this.maxPlayers,
        playerCount: this.playerCount,
        players: profiles,
        state: this.gameState,
      });
      for (let i = 0; i < this.playerCount; i++) {
        if (i !== seat && this.players[i]?.connected) {
          safeSend(this.players[i].ws, {
            type: "opponent_reconnected",
            playerIndex: seat,
            playerName: this.players[seat]?.name || `Player ${seat + 1}`,
            state: this.gameState,
          });
        }
      }
    } else {
      const connectedCount = this.players.filter((p) => p && p.connected).length;
      if (connectedCount >= this.maxPlayers) {
        this._startMatch();
      } else {
        this._broadcastWaitingLobby();
      }
    }

    server.addEventListener("message", (msg) => {
      try {
        const action = JSON.parse(msg.data);
        const currentSeat = this._seatOfSocket(server);
        if (currentSeat === -1) return;
        if (this.players[currentSeat]) {
          this.players[currentSeat].lastSeen = Date.now();
        }
        if (action.type === "pong") return;
        if (action.type === "ping") {
          safeSend(server, { type: "pong" });
          return;
        }
        this.handleGameAction(currentSeat, action);
      } catch (_) {}
    });

    server.addEventListener("close", () => {
      const currentSeat = this._seatOfSocket(server);
      if (currentSeat !== -1 && this.players[currentSeat]?.ws === server) {
        this._handlePlayerDisconnected(currentSeat, false);
      }
    });

    return new Response(null, {
      status: 101,
      webSocket: client,
    });
  }

  handleGameAction(playerIndex, action) {
    if (action.type === "START_MATCH") {
      if (!this.matchStarted && playerIndex === 0) {
        const connectedCount = this.players.filter((p) => p && p.connected).length;
        if (connectedCount >= 2) {
          this._startMatch();
        }
      }
      return;
    }

    if (action.type === "FORFEIT") {
      this._handlePlayerDisconnected(playerIndex, true);
      return;
    }

    if (action.type === "EMOTE") {
      const p = this.players[playerIndex];
      if (!p || !ALLOWED_EMOTES.has(action.emoteId)) return;
      const now = Date.now();
      if (now - (p.lastEmoteAt || 0) < EMOTE_COOLDOWN_MS) return;
      p.lastEmoteAt = now;
      this.broadcast({
        type: "emote",
        playerIndex,
        emoteId: action.emoteId,
      });
      return;
    }

    if (action.type === "REMATCH_REQUEST") {
      if (!this.gameState.isGameOver) return;
      const p = this.players[playerIndex];
      if (!p || !p.connected) return;
      p.rematchRequested = true;

      const connectedEntries = [];
      const readySeats = [];
      for (let i = 0; i < this.players.length; i++) {
        const seatPlayer = this.players[i];
        if (seatPlayer && seatPlayer.connected) {
          connectedEntries.push(seatPlayer);
          if (seatPlayer.rematchRequested) {
            readySeats.push(i);
          }
        }
      }

      if (
        connectedEntries.length >= 2 &&
        readySeats.length === connectedEntries.length
      ) {
        this.players = connectedEntries;
        this.playerCount = this.players.length;
        this._resolveDistinctAvatars(this.players);
        this.firstPlayer = (this.firstPlayer + 1) % this.playerCount;
        const target = this.gameState.targetScore || 4;
        this.gameState = this._createInitialGameState(
          this.firstPlayer,
          target,
          this.playerCount
        );
        this.gameState.turnDeadline = Date.now() + TURN_TIMEOUT_MS;
        this.timeouts = Array(this.playerCount).fill(0);
        this.remainingTurnMs = null;
        this.moveSeq = 0;
        for (const sp of this.players) {
          sp.rematchRequested = false;
        }

        const profiles = this._getProfilesSnapshot();
        for (let i = 0; i < this.playerCount; i++) {
          if (this.players[i]?.connected) {
            safeSend(this.players[i].ws, {
              type: "rematch_started",
              assignedIndex: i,
              maxPlayers: this.maxPlayers,
              playerCount: this.playerCount,
              players: profiles,
              state: this.gameState,
            });
          }
        }
      } else {
        this.broadcast({
          type: "rematch_requested",
          playerIndex,
          readySeats,
          neededCount: connectedEntries.length,
        });
      }
      return;
    }

    if (action.type === "REMATCH_DECLINE") {
      const p = this.players[playerIndex];
      if (p) {
        p.rematchRequested = false;
      }
      this.broadcast({
        type: "rematch_declined",
        playerIndex,
      });
      return;
    }

    if (!this.matchStarted || this.gameState.isGameOver) return;
    if (this.gameState.eliminatedPlayers?.[playerIndex]) return;

    if (action.type === "ROLL_RESULT") {
      if (this.gameState.turn !== playerIndex || !this.gameState.canRoll) return;

      const roll = action.rollName;
      this.gameState.rollsLeft.push(roll);
      this.gameState.lastActionWasCapture = false;
      this.gameState.lastMove = null;
      this.timeouts[playerIndex] = 0;
      this.gameState.turnDeadline = Date.now() + TURN_TIMEOUT_MS;

      if (roll === "Yut" || roll === "Mo") {
        this.gameState.canRoll = true;
      } else {
        this.gameState.canRoll = false;
      }

      this.broadcast({
        type: "state",
        state: this.gameState,
      });
    } else if (action.type === "MOVE") {
      if (this.gameState.turn !== playerIndex) return;

      if (
        Array.isArray(action.playerPieces) &&
        action.playerPieces.length >= this.playerCount
      ) {
        this.gameState.playerPieces = action.playerPieces
          .slice(0, this.playerCount)
          .map((arr) => (Array.isArray(arr) ? arr.slice(0, 4) : [-1, -1, -1, -1]));
        this.gameState.playerValues = Array.isArray(action.playerValues)
          ? action.playerValues
              .slice(0, this.playerCount)
              .map((arr) => (Array.isArray(arr) ? arr.slice(0, 4) : [1, 1, 1, 1]))
          : Array.from({ length: this.playerCount }, () => [1, 1, 1, 1]);
      } else {
        this.gameState.playerPieces[0] = action.p1Pieces || [-1, -1, -1, -1];
        this.gameState.playerPieces[1] = action.p2Pieces || [-1, -1, -1, -1];
        this.gameState.playerValues[0] = action.p1Values || [1, 1, 1, 1];
        this.gameState.playerValues[1] = action.p2Values || [1, 1, 1, 1];
      }
      // Keep eliminated seats cleared off the board
      for (let p = 0; p < this.playerCount; p++) {
        if (this.gameState.eliminatedPlayers?.[p]) {
          this.gameState.playerPieces[p] = [-1, -1, -1, -1];
          this.gameState.playerValues[p] = [1, 1, 1, 1];
        }
      }
      this._syncLegacyMirrors();

      this.gameState.lastActionWasCapture = !!action.isCapture;
      this.timeouts[playerIndex] = 0;

      // Record exact lastMove metadata so other clients animate the true path
      this.moveSeq += 1;
      this.gameState.lastMove = {
        seq: this.moveSeq,
        playerIndex,
        pieceIdx: typeof action.pieceIdx === "number" ? action.pieceIdx : -1,
        fromLoc: typeof action.fromLoc === "number" ? action.fromLoc : -1,
        toLoc: typeof action.toLoc === "number" ? action.toLoc : -1,
        rollUsed: action.rollUsed || "Do",
        isCapture: !!action.isCapture,
        isStack: !!action.isStack,
      };

      const rollIdx = this.gameState.rollsLeft.indexOf(action.rollUsed);
      if (rollIdx !== -1) {
        this.gameState.rollsLeft.splice(rollIdx, 1);
      }

      const previousTurn = this.gameState.turn;
      let nextTurn =
        typeof action.nextTurn === "number"
          ? action.nextTurn
          : this._nextActiveTurn(previousTurn);
      if (
        nextTurn < 0 ||
        nextTurn >= this.playerCount ||
        this.gameState.eliminatedPlayers?.[nextTurn]
      ) {
        nextTurn = this._nextActiveTurn(previousTurn);
      }
      this.gameState.turn = nextTurn;

      if (
        nextTurn !== previousTurn ||
        action.isCapture ||
        this.gameState.rollsLeft.length === 0
      ) {
        this.gameState.canRoll = true;
      }

      const targetScore = this.gameState.targetScore || 4;
      let completedWinner = -1;
      for (let p = 0; p < this.playerCount; p++) {
        if (this.gameState.eliminatedPlayers?.[p]) continue;
        let score = 0;
        const pPieces = this.gameState.playerPieces[p] || [];
        const pValues = this.gameState.playerValues[p] || [];
        for (let i = 0; i < 4; i++) {
          if (pPieces[i] === 32) {
            score += pValues[i] ? Number(pValues[i]) : 1;
          }
        }
        if (score >= targetScore) {
          completedWinner = p;
          break;
        }
      }

      if (completedWinner !== -1) {
        this.gameState.isGameOver = true;
        this.gameState.winnerIndex = completedWinner;
        this.gameState.endReason = "completed";
        this.gameState.turnDeadline = null;
      } else {
        this.gameState.turnDeadline = Date.now() + TURN_TIMEOUT_MS;
      }

      if (this.gameState.rollsLeft.length === 0) {
        this.gameState.canRoll = true;
      }

      this.broadcast({
        type: "state",
        state: this.gameState,
      });
    }
  }

  broadcast(message) {
    const payload = JSON.stringify(message);
    for (const player of this.players) {
      if (player && player.connected && player.ws) {
        safeSend(player.ws, payload);
      }
    }
  }
}

// ============================================================================
// Router worker
// ============================================================================
export default {
  async fetch(request, env) {
    const url = new URL(request.url);

    if (request.method === "OPTIONS") {
      return new Response(null, { headers: CORS_HEADERS });
    }

    if (url.pathname === "/lobby" || url.pathname === "/lobby/status") {
      const id = env.YUT_LOBBY.idFromName("global_lobby");
      const stub = env.YUT_LOBBY.get(id);
      return stub.fetch(request);
    } else if (url.pathname === "/game") {
      const room = url.searchParams.get("room");
      if (!room) {
        return new Response("Missing room parameter", { status: 400, headers: CORS_HEADERS });
      }
      const id = env.YUT_GAME_ROOM.idFromName(room);
      const stub = env.YUT_GAME_ROOM.get(id);
      return stub.fetch(request);
    }

    return new Response("Not found", { status: 404, headers: CORS_HEADERS });
  },
};
