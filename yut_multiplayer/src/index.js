import { DurableObject } from "cloudflare:workers";
import { containsProfanity } from "../../shared/profanity.js";

const MIN_CLIENT_VERSION = "4.3.0";
const TURN_TIMEOUT_MS = 40000;
const RECONNECT_GRACE_MS = 25000;
const HEARTBEAT_INTERVAL_MS = 10000;
const HEARTBEAT_STALE_MS = 22000;
const EMOTE_COOLDOWN_MS = 1200;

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
// Stateful Game Room Object (Quick Match + Private Rooms + Reconnect + Timers)
// ============================================================================
export class YutGameRoom extends DurableObject {
  constructor(ctx, env) {
    super(ctx, env);
    this.players = [null, null];
    this.isPrivate = false;
    this.roomCode = "";
    this.matchStarted = false;
    this.moveSeq = 0;
    this.firstPlayer = 0;
    this.timeouts = [0, 0];
    this.tickTimer = null;
    this.lastHeartbeatAt = Date.now();
    this.gameState = this._createInitialGameState(0, 4);
  }

  _createInitialGameState(startingTurn = 0, targetScore = 4) {
    return {
      turn: startingTurn,
      p1Pieces: [-1, -1, -1, -1],
      p2Pieces: [-1, -1, -1, -1],
      p1Values: [1, 1, 1, 1],
      p2Values: [1, 1, 1, 1],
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

  _ensureTickLoop() {
    if (this.tickTimer) return;
    this.lastHeartbeatAt = Date.now();
    this.tickTimer = setInterval(() => this._onTick(), 1000);
  }

  _stopTickLoopIfEmpty() {
    const anySeat = this.players[0] !== null || this.players[1] !== null;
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
      for (let i = 0; i < 2; i++) {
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
      this.players[0]?.connected &&
      this.players[1]?.connected &&
      this.gameState.turnDeadline &&
      now >= this.gameState.turnDeadline
    ) {
      const timedOutIdx = this.gameState.turn;
      this.timeouts[timedOutIdx] = (this.timeouts[timedOutIdx] || 0) + 1;

      if (this.timeouts[timedOutIdx] >= 2) {
        const winnerIdx = (timedOutIdx + 1) % 2;
        this.gameState.isGameOver = true;
        this.gameState.winnerIndex = winnerIdx;
        this.gameState.endReason = "timeout";
        this.gameState.turnDeadline = null;
        this.broadcast({
          type: "turn_timeout_forfeit",
          playerIndex: timedOutIdx,
          winnerIndex: winnerIdx,
          state: this.gameState,
        });
      } else {
        this.gameState.turn = (timedOutIdx + 1) % 2;
        this.gameState.rollsLeft = [];
        this.gameState.canRoll = true;
        this.gameState.lastActionWasCapture = false;
        this.gameState.lastMove = null;
        this.gameState.turnDeadline = now + TURN_TIMEOUT_MS;
        this.broadcast({
          type: "turn_timeout",
          playerIndex: timedOutIdx,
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

  _handlePlayerDisconnected(seatIndex, intentionalForfeit) {
    const player = this.players[seatIndex];
    if (!player) return;

    // If intentional forfeit or game already over or opponent never joined yet
    if (intentionalForfeit || this.gameState.isGameOver || !this.matchStarted) {
      this._clearGraceTimer(player);
      this.players[seatIndex] = null;

      if (!this.gameState.isGameOver && this.matchStarted) {
        this.gameState.isGameOver = true;
        this.gameState.winnerIndex = (seatIndex + 1) % 2;
        this.gameState.endReason = "forfeit";
        this.gameState.turnDeadline = null;
        this.broadcast({
          type: "opponent_disconnected",
          playerIndex: seatIndex,
          intentional: true,
        });
      } else {
        this.broadcast({
          type: "opponent_left",
          playerIndex: seatIndex,
        });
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
    player.remainingTurnMs = this.gameState.turnDeadline
      ? Math.max(5000, this.gameState.turnDeadline - Date.now())
      : TURN_TIMEOUT_MS;
    this.gameState.turnDeadline = null;

    this.broadcast({
      type: "opponent_reconnecting",
      playerIndex: seatIndex,
      graceSeconds: Math.round(RECONNECT_GRACE_MS / 1000),
    });

    this._clearGraceTimer(player);
    player.graceTimer = setTimeout(() => {
      const current = this.players[seatIndex];
      if (current && !current.connected && !this.gameState.isGameOver) {
        this.players[seatIndex] = null;
        this.gameState.isGameOver = true;
        this.gameState.winnerIndex = (seatIndex + 1) % 2;
        this.gameState.endReason = "disconnect_timeout";
        this.gameState.turnDeadline = null;
        this.broadcast({
          type: "opponent_disconnected",
          playerIndex: seatIndex,
        });
        this._stopTickLoopIfEmpty();
      }
    }, RECONNECT_GRACE_MS);
  }

  async fetch(request) {
    const url = new URL(request.url);

    if (request.method === "OPTIONS") {
      return new Response(null, { headers: CORS_HEADERS });
    }

    // HTTP room status check for validating private room codes
    if (
      request.headers.get("Upgrade") !== "websocket" &&
      url.searchParams.get("action") === "status"
    ) {
      const occupied = (this.players[0] ? 1 : 0) + (this.players[1] ? 1 : 0);
      return new Response(
        JSON.stringify({
          exists: occupied > 0,
          playerCount: occupied,
          isFull: occupied >= 2,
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

    // Determine seat (supports reconnect by playerId AND auto-seating for private rooms)
    let seat = -1;
    let isReconnect = false;

    if (playerId) {
      for (let i = 0; i < 2; i++) {
        if (this.players[i] && this.players[i].playerId === playerId) {
          seat = i;
          isReconnect = true;
          break;
        }
      }
    }

    if (seat === -1) {
      if (rawPlayerIndex === "auto") {
        if (!this.players[0]) {
          seat = 0;
        } else if (!this.players[1]) {
          seat = 1;
        } else {
          safeSend(server, {
            type: "room_full",
            message: "This room is already full.",
          });
          server.close();
          return new Response(null, { status: 101, webSocket: client });
        }
      } else {
        const parsed = parseInt(rawPlayerIndex, 10);
        seat = parsed === 1 ? 1 : 0;
        if (this.players[seat] && this.players[seat].playerId === playerId) {
          isReconnect = true;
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
      if (existing.remainingTurnMs && !this.gameState.isGameOver && this.matchStarted) {
        this.gameState.turnDeadline = Date.now() + existing.remainingTurnMs;
        existing.remainingTurnMs = null;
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
    if (this.players[0] && this.players[1]) {
      if (!this.matchStarted) {
        this.matchStarted = true;
        this.gameState.turnDeadline = Date.now() + TURN_TIMEOUT_MS;
      }

      const profiles = [
        { name: this.players[0].name, avatar: this.players[0].avatar },
        { name: this.players[1].name, avatar: this.players[1].avatar },
      ];

      if (isReconnect) {
        safeSend(server, {
          type: "init",
          assignedIndex: seat,
          isReconnect: true,
          players: profiles,
          state: this.gameState,
        });
        const otherSeat = (seat + 1) % 2;
        if (this.players[otherSeat]?.connected) {
          safeSend(this.players[otherSeat].ws, {
            type: "opponent_reconnected",
            playerIndex: seat,
            state: this.gameState,
          });
        }
      } else {
        for (let i = 0; i < 2; i++) {
          if (this.players[i]?.connected) {
            safeSend(this.players[i].ws, {
              type: "init",
              assignedIndex: i,
              players: profiles,
              state: this.gameState,
            });
          }
        }
      }
    } else {
      safeSend(server, {
        type: "waiting_for_opponent",
        assignedIndex: seat,
        roomCode: this.roomCode,
        isPrivate: this.isPrivate,
        targetScore: this.gameState.targetScore,
      });
    }

    server.addEventListener("message", (msg) => {
      try {
        const action = JSON.parse(msg.data);
        if (this.players[seat]) {
          this.players[seat].lastSeen = Date.now();
        }
        if (action.type === "pong") return;
        if (action.type === "ping") {
          safeSend(server, { type: "pong" });
          return;
        }
        this.handleGameAction(seat, action);
      } catch (_) {}
    });

    server.addEventListener("close", () => {
      // Only trigger disconnect if this socket is still the active socket for this seat
      if (this.players[seat] && this.players[seat].ws === server) {
        this._handlePlayerDisconnected(seat, false);
      }
    });

    return new Response(null, {
      status: 101,
      webSocket: client,
    });
  }

  handleGameAction(playerIndex, action) {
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
      if (!p) return;
      p.rematchRequested = true;

      if (
        this.players[0]?.connected &&
        this.players[1]?.connected &&
        this.players[0].rematchRequested &&
        this.players[1].rematchRequested
      ) {
        this.firstPlayer = (this.firstPlayer + 1) % 2;
        const target = this.gameState.targetScore || 4;
        this.gameState = this._createInitialGameState(this.firstPlayer, target);
        this.gameState.turnDeadline = Date.now() + TURN_TIMEOUT_MS;
        this.timeouts = [0, 0];
        this.moveSeq = 0;
        this.players[0].rematchRequested = false;
        this.players[1].rematchRequested = false;

        this.broadcast({
          type: "rematch_started",
          state: this.gameState,
        });
      } else {
        this.broadcast({
          type: "rematch_requested",
          playerIndex,
        });
      }
      return;
    }

    if (action.type === "REMATCH_DECLINE") {
      this.broadcast({
        type: "rematch_declined",
        playerIndex,
      });
      return;
    }

    if (this.gameState.isGameOver) return;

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

      this.gameState.p1Pieces = action.p1Pieces;
      this.gameState.p2Pieces = action.p2Pieces;
      this.gameState.p1Values = action.p1Values || [1, 1, 1, 1];
      this.gameState.p2Values = action.p2Values || [1, 1, 1, 1];
      this.gameState.lastActionWasCapture = !!action.isCapture;
      this.timeouts[playerIndex] = 0;

      // Record exact lastMove metadata so opponent client animates the true path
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
      this.gameState.turn = action.nextTurn;

      if (
        action.nextTurn !== previousTurn ||
        action.isCapture ||
        this.gameState.rollsLeft.length === 0
      ) {
        this.gameState.canRoll = true;
      }

      const targetScore = this.gameState.targetScore || 4;
      let p1Score = 0;
      let p2Score = 0;
      for (let i = 0; i < 4; i++) {
        if (this.gameState.p1Pieces[i] === 32) {
          p1Score += this.gameState.p1Values ? this.gameState.p1Values[i] : 1;
        }
        if (this.gameState.p2Pieces[i] === 32) {
          p2Score += this.gameState.p2Values ? this.gameState.p2Values[i] : 1;
        }
      }

      if (action.isGameOver || p1Score >= targetScore) {
        this.gameState.isGameOver = true;
        this.gameState.winnerIndex = p2Score >= targetScore && p1Score < targetScore ? 1 : 0;
        this.gameState.turnDeadline = null;
      } else if (p2Score >= targetScore) {
        this.gameState.isGameOver = true;
        this.gameState.winnerIndex = 1;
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
