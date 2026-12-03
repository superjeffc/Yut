async function ensureOnlineColumns(db) {
  const cols = [
    "ALTER TABLE users ADD COLUMN online_games INTEGER DEFAULT 0",
    "ALTER TABLE users ADD COLUMN online_wins INTEGER DEFAULT 0",
    "ALTER TABLE users ADD COLUMN online_losses INTEGER DEFAULT 0",
  ];
  for (const sql of cols) {
    try {
      await db.prepare(sql).run();
    } catch (_) {
      // Column already exists
    }
  }
}

export async function onRequest(context) {
  const { request, env } = context;
  const url = new URL(request.url);
  const action = url.searchParams.get("action");

  // Allow CORS
  const corsHeaders = {
    "Access-Control-Allow-Origin": "*",
    "Access-Control-Allow-Methods": "GET, HEAD, POST, OPTIONS",
    "Access-Control-Allow-Headers": "Content-Type",
  };

  if (request.method === "OPTIONS") {
    return new Response(null, { headers: corsHeaders });
  }

  // Handle client_id action (GET)
  if (request.method === "GET" && action === "client_id") {
    return new Response(
      JSON.stringify({
        clientId: env.GOOGLE_CLIENT_ID || "223698446706-nf21ero1897j813o81db0nsmsrhavojs.apps.googleusercontent.com",
        androidClientId: env.ANDROID_GOOGLE_CLIENT_ID || "223698446706-bsii8tatf0giceemon51hj50c7u2pvn9.apps.googleusercontent.com"
      }),
      { headers: { ...corsHeaders, "Content-Type": "application/json" } }
    );
  }

  if (request.method !== "POST") {
    return new Response(JSON.stringify({ error: "Method not allowed" }), {
      status: 405,
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  }

  try {
    const db = env.DB;
    if (!db) {
      return new Response(JSON.stringify({ error: "Database binding DB not found" }), {
        status: 500,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    const body = await request.json();

    if (action === "google") {
      const { token } = body;
      if (!token) {
        return new Response(JSON.stringify({ error: "Google ID Token is required" }), {
          status: 400,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        });
      }

      // Verify token with Google's tokeninfo API
      const verifyRes = await fetch(`https://oauth2.googleapis.com/tokeninfo?id_token=${token}`);
      if (!verifyRes.ok) {
        return new Response(JSON.stringify({ error: "Invalid Google ID Token" }), {
          status: 401,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        });
      }

      const payload = await verifyRes.json();
      const googleId = payload.sub;
      const email = payload.email;
      const name = payload.given_name || (payload.name ? payload.name.split(" ")[0] : "Player");

      await ensureOnlineColumns(db);

      // Check if user exists in D1 SQL
      let user = await db.prepare("SELECT * FROM users WHERE google_id = ?").bind(googleId).first();

      const localCoins = body.coins || 0;
      const localAnimals = (body.unlockedAnimals || "Seal Penguin").split(" ").filter(Boolean);
      const localGames = body.games || 0;
      const localWins = body.wins || 0;
      const localLosses = body.losses || 0;
      const localOnlineGames = body.onlineGames || 0;
      const localOnlineWins = body.onlineWins || 0;
      const localOnlineLosses = body.onlineLosses || 0;

      if (!user) {
        await db.prepare(
          "INSERT INTO users (google_id, email, name, coins, unlocked_animals, games, wins, losses, online_games, online_wins, online_losses) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)"
        )
        .bind(
          googleId,
          email,
          name,
          localCoins,
          localAnimals.join(" "),
          localGames,
          localWins,
          localLosses,
          localOnlineGames,
          localOnlineWins,
          localOnlineLosses
        )
        .run();

        user = {
          coins: localCoins,
          unlocked_animals: localAnimals.join(" "),
          games: localGames,
          wins: localWins,
          losses: localLosses,
          online_games: localOnlineGames,
          online_wins: localOnlineWins,
          online_losses: localOnlineLosses,
        };
      }

      const dbCoins = user.coins || 0;
      const dbAnimals = (user.unlocked_animals || "Seal Penguin").split(" ").filter(Boolean);
      const dbGames = user.games || 0;
      const dbWins = user.wins || 0;
      const dbLosses = user.losses || 0;
      const dbOnlineGames = user.online_games || 0;
      const dbOnlineWins = user.online_wins || 0;
      const dbOnlineLosses = user.online_losses || 0;

      // Merge (take max/union; if coinsSpent flag is sent after purchase, respect lower local coins)
      const mergedCoins = body.coinsSpent ? localCoins : Math.max(localCoins, dbCoins);
      const mergedAnimalsSet = new Set([...localAnimals, ...dbAnimals]);
      const mergedAnimals = Array.from(mergedAnimalsSet).join(" ");
      const mergedGames = Math.max(localGames, dbGames);
      const mergedWins = Math.max(localWins, dbWins);
      const mergedLosses = Math.max(localLosses, dbLosses);
      const mergedOnlineGames = Math.max(localOnlineGames, dbOnlineGames);
      const mergedOnlineWins = Math.max(localOnlineWins, dbOnlineWins);
      const mergedOnlineLosses = Math.max(localOnlineLosses, dbOnlineLosses);

      await db.prepare(
        "UPDATE users SET coins = ?, unlocked_animals = ?, games = ?, wins = ?, losses = ?, online_games = ?, online_wins = ?, online_losses = ? WHERE google_id = ?"
      )
      .bind(
        mergedCoins,
        mergedAnimals,
        mergedGames,
        mergedWins,
        mergedLosses,
        mergedOnlineGames,
        mergedOnlineWins,
        mergedOnlineLosses,
        googleId
      )
      .run();

      return new Response(
        JSON.stringify({
          success: true,
          googleId,
          email,
          name,
          coins: mergedCoins,
          unlockedAnimals: mergedAnimals,
          games: mergedGames,
          wins: mergedWins,
          losses: mergedLosses,
          onlineGames: mergedOnlineGames,
          onlineWins: mergedOnlineWins,
          onlineLosses: mergedOnlineLosses,
        }),
        { headers: { ...corsHeaders, "Content-Type": "application/json" } }
      );
    }

    if (action === "delete_account") {
      const { email, googleId } = body;
      if (!email && !googleId) {
        return new Response(JSON.stringify({ error: "Email or Google ID is required" }), {
          status: 400,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        });
      }

      if (googleId) {
        await db.prepare("DELETE FROM users WHERE google_id = ?").bind(googleId).run();
      }
      if (email) {
        await db.prepare("DELETE FROM users WHERE email = ?").bind(email).run();
      }

      return new Response(
        JSON.stringify({ success: true, message: "Account and cloud save data purged successfully" }),
        { headers: { ...corsHeaders, "Content-Type": "application/json" } }
      );
    }

    return new Response(JSON.stringify({ error: "Invalid action" }), {
      status: 400,
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  } catch (err) {
    return new Response(JSON.stringify({ error: err.message }), {
      status: 500,
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  }
}
