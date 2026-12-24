import { onRequest as handleSync } from "../functions/api/sync.js";
import { onRequest as handleLeaderboard } from "../functions/api/leaderboard.js";
import { onRequest as handleAsyncGames } from "../functions/api/async_games.js";
import { onRequest as handleWsGame } from "../functions/api/ws/game.js";
import { onRequest as handleWsLobby } from "../functions/api/ws/lobby.js";

const API_ROUTES = {
  "/api/sync": handleSync,
  "/api/leaderboard": handleLeaderboard,
  "/api/async_games": handleAsyncGames,
  "/api/ws/game": handleWsGame,
  "/api/ws/lobby": handleWsLobby,
};

export default {
  async fetch(request, env, ctx) {
    const url = new URL(request.url);
    const normalizedPath =
      url.pathname.length > 1 && url.pathname.endsWith("/")
        ? url.pathname.slice(0, -1)
        : url.pathname;

    const handler = API_ROUTES[normalizedPath];
    if (handler) {
      return handler({ request, env, ctx });
    }

    if (normalizedPath.startsWith("/api/")) {
      return new Response(JSON.stringify({ error: "Not found" }), {
        status: 404,
        headers: { "Content-Type": "application/json" },
      });
    }

    return env.ASSETS.fetch(request);
  },
};
