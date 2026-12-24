#!/usr/bin/env node
/**
 * Pre-generates offline AI TTS voice announcer & quick-emote MP3 clips for Yut Nori
 * into `yut_flutter/assets/audio/voices/{ko,en}/<clipId>.mp3`.
 *
 * Uses Google Cloud Vertex AI Gemini TTS (`gemini-3.8-flash-tts` by default) with
 * zero runtime API calls in the Flutter app.
 *
 * Authentication (in priority order, matching the Vertex AI pattern across repos):
 *   1. `GOOGLE_APPLICATION_CREDENTIALS` — path to a GCP Service Account or ADC JSON file
 *   2. `VERTEX_AI_CREDENTIALS_JSON`     — inline GCP Service Account or ADC JSON string
 *      (with optional `VERTEX_AI_PROJECT` / `GOOGLE_CLOUD_PROJECT` and `VERTEX_AI_LOCATION`)
 *   3. `VERTEX_AI_API_KEY` (or `VERTEX_API_KEY`) — Vertex AI Express Mode API key
 *
 * Optional flags:
 *   --force              Regenerate clips even if target .mp3 already exists
 *   --only <id[,id...]>  Regenerate only specific clip IDs (e.g. `roll_yut` or `ko/roll_yut`)
 *   --lang <ko|en>       Generate only one language pack
 *   --model <id>         Override TTS model (default: gemini-3.8-flash-tts)
 *   --voice-ko <name>    Override Korean prebuilt voice (default: Laomedeia)
 *   --voice-en <name>    Override English prebuilt voice (default: Puck)
 *   --bitrate <rate>     MP3 bitrate for ffmpeg encoding (default: 48k)
 *   --dry-run            Print planned clips and auth diagnostics without calling API
 *   --help               Show usage
 */

import crypto from "node:crypto";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { spawnSync } from "node:child_process";
import { fileURLToPath } from "node:url";

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);
const REPO_ROOT = path.resolve(__dirname, "..");
const VOICES_DIR = path.join(REPO_ROOT, "yut_flutter", "assets", "audio", "voices");

const DEFAULT_MODEL = "gemini-3.8-flash-tts";
const DEFAULT_LOCATION = "global";
const DEFAULT_BITRATE = "48k";
const DEFAULT_VOICES = {
  ko: "Laomedeia",
  en: "Puck",
};

const OAUTH_TOKEN_URL = "https://oauth2.googleapis.com/token";
const CLOUD_PLATFORM_SCOPE = "https://www.googleapis.com/auth/cloud-platform";
const RETRYABLE_STATUS_CODES = new Set([408, 429, 500, 502, 503, 504]);

// ============================================================================
// VOICE LINE MANIFEST (17 clips x 2 languages = 34 clips)
// Note: Gemini 3.8 TTS treats `parts[].text` strictly as a verbatim transcript.
// All performance, tone, pacing, and pronunciation cues go in `speechMetadata.style`.
// ============================================================================
export const VOICE_MANIFEST = {
  ko: [
    // Stick Roll Callouts (6)
    {
      id: "roll_do",
      text: "도!",
      style: "Warm, bright, energetic Korean traditional board game announcer calling a crisp single-step roll; clear Seoul Korean pronunciation, lively and upbeat, short and punchy.",
    },
    {
      id: "roll_gae",
      text: "개!",
      style: "Warm, bright, energetic Korean traditional board game announcer calling a two-step roll; clear Seoul Korean pronunciation, cheerful and snappy.",
    },
    {
      id: "roll_geol",
      text: "걸!",
      style: "Warm, enthusiastic Korean game-show announcer calling a strong three-step roll; clear Seoul Korean pronunciation, lively rising energy.",
    },
    {
      id: "roll_yut",
      text: "윷! 한 번 더!",
      style: "Excited, celebratory Korean game-show host shouting a rare four-step Yut bonus roll; joyful, high energy, crisp and quick.",
    },
    {
      id: "roll_mo",
      text: "모! 한 번 더!",
      style: "Thrilled, jubilant Korean game-show host shouting a jackpot five-step Mo bonus roll; ecstatic, warm, punchy celebration.",
    },
    {
      id: "roll_backdo",
      text: "빽도!",
      style: "Playful, mischievous Korean game-show announcer calling a surprise Back-Do reverse roll; teasing, lively, punchy.",
    },

    // Big-Play Event Callouts (5)
    {
      id: "event_capture",
      text: "잡았다! 한 번 더!",
      style: "Triumphant, high-energy Korean game-show host reacting to capturing an opponent piece; dramatic punch followed by enthusiastic bonus-roll hype.",
    },
    {
      id: "event_stack",
      text: "업기!",
      style: "Clever, upbeat Korean game-show announcer celebrating stacking allied pieces together; warm, crisp, confident.",
    },
    {
      id: "event_finish",
      text: "골인!",
      style: "Cheerful, victorious Korean game-show announcer celebrating a piece crossing the finish line; bright, uplifting, crisp.",
    },
    {
      id: "event_win",
      text: "승리!",
      style: "Grand, joyful, celebratory Korean game-show host announcing a match victory; warm, triumphant, sparkling energy.",
    },
    {
      id: "event_lose",
      text: "아쉽네요!",
      style: "Warm, friendly, encouraging Korean game-show host after a close defeat; empathetic, upbeat sportsmanship, gentle smile in voice.",
    },

    // Voiced Quick Emotes (6 — matching yut_flutter/lib/widgets/emote_bar.dart)
    {
      id: "emote_nice_roll",
      text: "오, 나이스!",
      style: "Warm, impressed, friendly Korean gamer complimenting a great throw; bright, lively, short and punchy.",
    },
    {
      id: "emote_nooo",
      text: "아이고, 안 돼!",
      style: "Playfully dramatic, comic-gasp Korean reaction to an unlucky twist; expressive, lighthearted, short and punchy.",
    },
    {
      id: "emote_lucky",
      text: "와, 대박!",
      style: "Amazed, delighted Korean reaction to incredible luck; bright, playful disbelief, quick and energetic.",
    },
    {
      id: "emote_lets_go",
      text: "가자!",
      style: "Hyped, spirited, pumped-up Korean cheer rallying momentum; energetic, crisp, punchy.",
    },
    {
      id: "emote_oops",
      text: "아이쿠!",
      style: "Playful, lighthearted, sheepish Korean exclamation after a funny slip; warm, cute, quick.",
    },
    {
      id: "emote_gg",
      text: "잘 뒀어요!",
      style: "Warm, cheerful, sportsmanlike Korean board-game farewell thanking an opponent for a great match; friendly and upbeat.",
    },
  ],

  en: [
    // Stick Roll Callouts (6)
    {
      id: "roll_do",
      text: "Do!",
      style: "Warm, bright, energetic game-show announcer calling a Korean Yut Nori board game roll; pronounce 'Do' like 'doh' (rhymes with 'go'), crisp, short, and upbeat.",
    },
    {
      id: "roll_gae",
      text: "Gae!",
      style: "Warm, bright, energetic game-show announcer calling a Korean Yut Nori board game roll; pronounce 'Gae' like 'geh' (rhymes with 'get' without the t), lively and snappy.",
    },
    {
      id: "roll_geol",
      text: "Geol!",
      style: "Enthusiastic, warm game-show announcer calling a Korean Yut Nori board game roll; pronounce 'Geol' like 'gull', bright rising energy, punchy.",
    },
    {
      id: "roll_yut",
      text: "Yut! Roll again!",
      style: "Excited, celebratory game-show host shouting a rare bonus roll in Korean Yut Nori; pronounce 'Yut' like 'yoot', thrilled and punchy.",
    },
    {
      id: "roll_mo",
      text: "Mo! Five spaces!",
      style: "Jubilant, thrilled game-show host shouting the rarest jackpot roll in Korean Yut Nori; pronounce 'Mo' like 'moh', electric celebration, crisp and quick.",
    },
    {
      id: "roll_backdo",
      text: "Back Do!",
      style: "Playful, mischievous game-show host calling a surprise reverse roll in Korean Yut Nori; pronounce 'Do' like 'doh', teasing and punchy.",
    },

    // Big-Play Event Callouts (5)
    {
      id: "event_capture",
      text: "Captured! Roll again!",
      style: "Triumphant, high-energy game-show host reacting to capturing an opponent's piece; exciting punch followed by energetic bonus-roll hype.",
    },
    {
      id: "event_stack",
      text: "Stacked!",
      style: "Clever, upbeat game-show announcer celebrating teaming pieces together; confident, bright, and crisp.",
    },
    {
      id: "event_finish",
      text: "Home safe!",
      style: "Cheerful, victorious game-show announcer celebrating a piece finishing the race; warm, uplifting, crisp.",
    },
    {
      id: "event_win",
      text: "Victory!",
      style: "Grand, joyful, celebratory game-show host announcing a match win; warm, triumphant, radiant energy.",
    },
    {
      id: "event_lose",
      text: "Good game!",
      style: "Warm, gracious, encouraging game-show host after a close loss; friendly smile in voice, upbeat sportsmanship.",
    },

    // Voiced Quick Emotes (6 — matching yut_flutter/lib/widgets/emote_bar.dart)
    {
      id: "emote_nice_roll",
      text: "Nice roll!",
      style: "Warm, enthusiastic, impressed player complimenting a great throw; lively, genuine, short and punchy.",
    },
    {
      id: "emote_nooo",
      text: "Nooo!",
      style: "Playfully dramatic, lighthearted comic groan reacting to a wild twist; fun, expressive, brief and punchy.",
    },
    {
      id: "emote_lucky",
      text: "So lucky!",
      style: "Amazed, amused, bright reaction to an unbelievable lucky roll; playful disbelief, upbeat and quick.",
    },
    {
      id: "emote_lets_go",
      text: "Let's go!",
      style: "Hyped, joyful, pumped-up cheer building momentum; energetic, crisp, punchy.",
    },
    {
      id: "emote_oops",
      text: "Oops!",
      style: "Playful, lighthearted, sheepish reaction to a funny little mistake; warm, cute, snappy.",
    },
    {
      id: "emote_gg",
      text: "GG!",
      style: "Warm, friendly, upbeat gamer sign-off after a fun match; cheerful and sportsmanlike.",
    },
  ],
};

// ============================================================================
// OPTIONAL .env LOADER (no external dependencies)
// ============================================================================
function loadDotEnvIfPresent() {
  const candidates = [
    path.join(REPO_ROOT, ".env.local"),
    path.join(REPO_ROOT, ".env"),
  ];
  for (const filePath of candidates) {
    if (!fs.existsSync(filePath)) continue;
    const raw = fs.readFileSync(filePath, "utf8");
    for (const line of raw.split(/\r?\n/)) {
      const trimmed = line.trim();
      if (!trimmed || trimmed.startsWith("#")) continue;
      const eq = trimmed.indexOf("=");
      if (eq <= 0) continue;
      const key = trimmed.slice(0, eq).trim();
      let val = trimmed.slice(eq + 1).trim();
      if (
        (val.startsWith('"') && val.endsWith('"')) ||
        (val.startsWith("'") && val.endsWith("'"))
      ) {
        val = val.slice(1, -1);
      }
      if (!(key in process.env)) {
        process.env[key] = val;
      }
    }
  }
}

// ============================================================================
// CLI ARGUMENT PARSER
// ============================================================================
function parseArgs(argv) {
  const opts = {
    force: false,
    only: null,
    lang: null,
    model: process.env.VERTEX_AI_TTS_MODEL?.trim() || DEFAULT_MODEL,
    voiceKo: process.env.VOICE_KO?.trim() || DEFAULT_VOICES.ko,
    voiceEn: process.env.VOICE_EN?.trim() || DEFAULT_VOICES.en,
    bitrate: process.env.VOICE_BITRATE?.trim() || DEFAULT_BITRATE,
    dryRun: false,
    help: false,
  };

  for (let i = 0; i < argv.length; i++) {
    const arg = argv[i];
    if (arg === "--force" || arg === "-f") {
      opts.force = true;
    } else if (arg === "--dry-run") {
      opts.dryRun = true;
    } else if (arg === "--help" || arg === "-h") {
      opts.help = true;
    } else if (arg === "--only") {
      const next = argv[++i];
      if (!next) throw new Error("--only requires a clip ID (e.g. --only roll_yut)");
      const tokens = next.split(",").map((s) => s.trim()).filter(Boolean);
      opts.only = opts.only ? [...opts.only, ...tokens] : tokens;
    } else if (arg.startsWith("--only=")) {
      const tokens = arg.slice("--only=".length).split(",").map((s) => s.trim()).filter(Boolean);
      opts.only = opts.only ? [...opts.only, ...tokens] : tokens;
    } else if (arg === "--lang") {
      opts.lang = (argv[++i] || "").trim().toLowerCase();
    } else if (arg.startsWith("--lang=")) {
      opts.lang = arg.slice("--lang=".length).trim().toLowerCase();
    } else if (arg === "--model") {
      opts.model = (argv[++i] || "").trim();
    } else if (arg.startsWith("--model=")) {
      opts.model = arg.slice("--model=".length).trim();
    } else if (arg === "--voice-ko") {
      opts.voiceKo = (argv[++i] || "").trim();
    } else if (arg === "--voice-en") {
      opts.voiceEn = (argv[++i] || "").trim();
    } else if (arg === "--bitrate") {
      opts.bitrate = (argv[++i] || "").trim();
    } else {
      throw new Error(`Unknown argument: ${arg}`);
    }
  }

  if (opts.lang && opts.lang !== "ko" && opts.lang !== "en") {
    throw new Error(`Invalid --lang value "${opts.lang}". Expected "ko" or "en".`);
  }
  return opts;
}

function printUsage() {
  console.log(`Usage: node scripts/generate_voice_pack.mjs [options]

Options:
  --force                 Overwrite existing MP3 files
  --only <clipId[,...]>   Generate only selected clip(s), e.g. --only roll_yut or --only ko/roll_do
  --lang <ko|en>          Generate only Korean or English clips
  --model <modelId>       Vertex AI TTS model (default: ${DEFAULT_MODEL})
  --voice-ko <voice>      Korean prebuilt voice (default: ${DEFAULT_VOICES.ko})
  --voice-en <voice>      English prebuilt voice (default: ${DEFAULT_VOICES.en})
  --bitrate <rate>        Mono MP3 bitrate when using ffmpeg (default: ${DEFAULT_BITRATE})
  --dry-run               Show planned clips and auth mode without making API calls
  --help                  Show this help message

Auth environment variables (first match wins):
  GOOGLE_APPLICATION_CREDENTIALS   Path to GCP Service Account or ADC JSON file
  VERTEX_AI_CREDENTIALS_JSON       Inline GCP Service Account or ADC JSON string
  VERTEX_AI_API_KEY                Vertex AI Express Mode API key
`);
}

// ============================================================================
// VERTEX AI AUTHENTICATION (Service Account / ADC OAuth2 OR Express API Key)
// Matches the Vertex AI client pattern in superjeffc's repositories.
// ============================================================================
let cachedOAuthToken = null;

function parseCredentialsJson(raw) {
  if (!raw?.trim()) return null;
  let content = raw.trim();
  // Also allow passing a file path in VERTEX_AI_CREDENTIALS_JSON
  if (!content.startsWith("{") && fs.existsSync(content)) {
    content = fs.readFileSync(content, "utf8");
  }
  try {
    const obj = JSON.parse(content);
    if (
      obj.type === "service_account" &&
      typeof obj.private_key === "string" &&
      typeof obj.client_email === "string"
    ) {
      return {
        type: "service_account",
        project_id: typeof obj.project_id === "string" ? obj.project_id.trim() : undefined,
        private_key: obj.private_key,
        client_email: obj.client_email,
        token_uri: typeof obj.token_uri === "string" ? obj.token_uri : undefined,
      };
    }
    if (
      obj.type === "authorized_user" &&
      typeof obj.client_id === "string" &&
      typeof obj.client_secret === "string" &&
      typeof obj.refresh_token === "string"
    ) {
      return {
        type: "authorized_user",
        client_id: obj.client_id,
        client_secret: obj.client_secret,
        refresh_token: obj.refresh_token,
        quota_project_id:
          typeof obj.quota_project_id === "string" ? obj.quota_project_id.trim() : undefined,
      };
    }
  } catch {
    return null;
  }
  return null;
}

function loadVertexConfig(modelOverride) {
  let credentialsJson = process.env.VERTEX_AI_CREDENTIALS_JSON?.trim() || undefined;
  const credPath = process.env.GOOGLE_APPLICATION_CREDENTIALS?.trim();
  if (!credentialsJson && credPath) {
    if (!fs.existsSync(credPath)) {
      throw new Error(`GOOGLE_APPLICATION_CREDENTIALS file not found: ${credPath}`);
    }
    credentialsJson = fs.readFileSync(credPath, "utf8");
  }

  const parsedCreds = parseCredentialsJson(credentialsJson);
  const projectId =
    process.env.VERTEX_AI_PROJECT?.trim() ||
    process.env.GOOGLE_CLOUD_PROJECT?.trim() ||
    process.env.GCLOUD_PROJECT?.trim() ||
    (parsedCreds?.type === "service_account"
      ? parsedCreds.project_id
      : parsedCreds?.quota_project_id) ||
    undefined;

  const location =
    process.env.VERTEX_AI_LOCATION?.trim() ||
    process.env.GOOGLE_CLOUD_LOCATION?.trim() ||
    DEFAULT_LOCATION;

  const apiKey =
    process.env.VERTEX_AI_API_KEY?.trim() ||
    process.env.VERTEX_API_KEY?.trim() ||
    undefined;

  const model = (modelOverride || DEFAULT_MODEL).replace(/^models\//, "");

  return { parsedCreds, projectId, location, apiKey, model };
}

function base64Url(input) {
  const buf = Buffer.isBuffer(input) ? input : Buffer.from(input, "utf8");
  return buf.toString("base64").replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/g, "");
}

function signServiceAccountJwt(creds, nowSec) {
  const header = base64Url(JSON.stringify({ alg: "RS256", typ: "JWT" }));
  const payload = base64Url(
    JSON.stringify({
      iss: creds.client_email,
      scope: CLOUD_PLATFORM_SCOPE,
      aud: creds.token_uri || OAUTH_TOKEN_URL,
      iat: nowSec,
      exp: nowSec + 3600,
    })
  );
  const unsigned = `${header}.${payload}`;
  const signer = crypto.createSign("RSA-SHA256");
  signer.update(unsigned);
  signer.end();
  const signature = signer.sign(creds.private_key);
  return `${unsigned}.${base64Url(signature)}`;
}

async function fetchOAuthAccessToken(creds, forceRefresh = false) {
  const nowMs = Date.now();
  if (!forceRefresh && cachedOAuthToken && cachedOAuthToken.expiresAtMs > nowMs + 60_000) {
    return cachedOAuthToken.accessToken;
  }

  let tokenUrl = OAUTH_TOKEN_URL;
  let formBody;
  if (creds.type === "service_account") {
    tokenUrl = creds.token_uri || OAUTH_TOKEN_URL;
    const assertion = signServiceAccountJwt(creds, Math.floor(nowMs / 1000));
    formBody = new URLSearchParams({
      grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
      assertion,
    });
  } else {
    formBody = new URLSearchParams({
      grant_type: "refresh_token",
      client_id: creds.client_id,
      client_secret: creds.client_secret,
      refresh_token: creds.refresh_token,
    });
  }

  const res = await fetch(tokenUrl, {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: formBody.toString(),
  });

  if (!res.ok) {
    const detail = (await res.text().catch(() => "")).slice(0, 400);
    throw new Error(`Vertex AI OAuth token exchange failed (HTTP ${res.status}): ${detail}`);
  }

  const data = await res.json();
  if (!data.access_token) {
    throw new Error("Vertex AI OAuth token exchange returned no access_token");
  }
  const ttlSec = typeof data.expires_in === "number" && Number.isFinite(data.expires_in)
    ? data.expires_in
    : 3000;
  cachedOAuthToken = {
    accessToken: data.access_token,
    expiresAtMs: nowMs + Math.max(120, ttlSec) * 1000,
  };
  return data.access_token;
}

function buildVertexHost(location) {
  if (location === "global") return "aiplatform.googleapis.com";
  if (location === "us" || location === "eu") {
    return `aiplatform.${location}.rep.googleapis.com`;
  }
  return `${encodeURIComponent(location)}-aiplatform.googleapis.com`;
}

async function resolveVertexTarget(config, forceRefresh = false) {
  if (config.parsedCreds) {
    if (!config.projectId) {
      throw new Error(
        "Vertex AI credentials are missing a GCP project ID. Set VERTEX_AI_PROJECT / GOOGLE_CLOUD_PROJECT or include project_id in your service account JSON."
      );
    }
    const accessToken = await fetchOAuthAccessToken(config.parsedCreds, forceRefresh);
    const host = buildVertexHost(config.location);
    return {
      endpoint: `https://${host}/v1/projects/${encodeURIComponent(
        config.projectId
      )}/locations/${encodeURIComponent(
        config.location
      )}/publishers/google/models/${encodeURIComponent(config.model)}:generateContent`,
      headers: {
        "Content-Type": "application/json",
        Authorization: `Bearer ${accessToken}`,
        "X-Goog-User-Project": config.projectId,
      },
      usesOAuth: true,
      mode: config.parsedCreds.type,
    };
  }

  if (config.apiKey) {
    return {
      endpoint: `https://aiplatform.googleapis.com/v1/publishers/google/models/${encodeURIComponent(
        config.model
      )}:generateContent`,
      headers: {
        "Content-Type": "application/json",
        "x-goog-api-key": config.apiKey,
      },
      usesOAuth: false,
      mode: "api_key",
    };
  }

  throw new Error(
    "Vertex AI is not configured. Set GOOGLE_APPLICATION_CREDENTIALS (path to service-account/ADC JSON), VERTEX_AI_CREDENTIALS_JSON, or VERTEX_AI_API_KEY."
  );
}

// ============================================================================
// VERTEX AI GEMINI 3.8 FLASH TTS CALL
// ============================================================================
async function sleep(ms) {
  return new Promise((resolve) => setTimeout(resolve, ms));
}

async function synthesizeClip({ config, clip, voiceName, requestMp3Directly, maxRetries = 4 }) {
  const payload = {
    contents: [
      {
        role: "user",
        parts: [
          {
            text: clip.text,
            speechMetadata: {
              style: clip.style,
            },
          },
        ],
      },
    ],
    generationConfig: {
      responseModalities: ["AUDIO"],
      speechConfig: {
        voiceConfig: {
          voice: voiceName,
        },
      },
      ...(requestMp3Directly
        ? {
            responseFormat: [
              {
                audio: {
                  mimeType: "AUDIO_MP3",
                  sampleRate: 44100,
                },
              },
            ],
          }
        : {}),
    },
  };

  let forceRefresh = false;
  let lastError = new Error("Vertex AI TTS request failed");

  for (let attempt = 1; attempt <= maxRetries; attempt++) {
    try {
      const target = await resolveVertexTarget(config, forceRefresh);
      forceRefresh = false;

      const res = await fetch(target.endpoint, {
        method: "POST",
        headers: target.headers,
        body: JSON.stringify(payload),
        signal: AbortSignal.timeout(60_000),
      });

      if (res.status === 401 && target.usesOAuth && attempt < maxRetries) {
        forceRefresh = true;
        continue;
      }

      if (!res.ok) {
        const errDetail = (await res.text().catch(() => "")).slice(0, 500);
        lastError = new Error(`Vertex AI TTS HTTP ${res.status}: ${errDetail}`);
        if (RETRYABLE_STATUS_CODES.has(res.status) && attempt < maxRetries) {
          const delayMs = attempt * 1800;
          console.warn(`  Retry ${attempt}/${maxRetries} after HTTP ${res.status} (${delayMs}ms)...`);
          await sleep(delayMs);
          continue;
        }
        throw lastError;
      }

      const data = await res.json();
      const parts = data?.candidates?.[0]?.content?.parts ?? [];
      let inline = null;
      for (const part of parts) {
        const candidateInline = part.inlineData ?? part.inline_data;
        if (candidateInline?.data) {
          inline = candidateInline;
          break;
        }
      }

      if (!inline?.data) {
        const reason =
          data?.promptFeedback?.blockReason ||
          data?.candidates?.[0]?.finishReason ||
          "NO_AUDIO_DATA";
        lastError = new Error(`Vertex AI TTS returned no audio data (${reason})`);
        if (attempt < maxRetries) {
          await sleep(attempt * 1200);
          continue;
        }
        throw lastError;
      }

      const audioBuffer = Buffer.from(inline.data, "base64");
      const mimeType = (inline.mimeType ?? inline.mime_type ?? "audio/wav").toLowerCase();
      if (audioBuffer.length < 128) {
        throw new Error(`Audio payload suspiciously small (${audioBuffer.length} bytes)`);
      }
      return { audioBuffer, mimeType };
    } catch (err) {
      const errorObj = err instanceof Error ? err : new Error(String(err));
      lastError = errorObj;
      const isPermanent =
        errorObj.message.includes("not configured") ||
        errorObj.message.includes("missing a GCP project ID") ||
        /HTTP 4(?!29\b)\d\d/.test(errorObj.message);
      if (!isPermanent && attempt < maxRetries) {
        const delayMs = attempt * 1500;
        console.warn(`  Attempt ${attempt}/${maxRetries} failed (${errorObj.message}); retrying...`);
        await sleep(delayMs);
        continue;
      }
      throw errorObj;
    }
  }
  throw lastError;
}

// ============================================================================
// FFMPEG SILENCE TRIMMING, LOUDNESS NORMALIZATION & COMPACT MONO MP3 ENCODING
// ============================================================================
function checkFfmpegAvailable() {
  const res = spawnSync("ffmpeg", ["-version"], { encoding: "utf8" });
  return res.status === 0;
}

function wrapRawPcmAsWav(pcmBuffer, sampleRate = 24000, channels = 1, bitDepth = 16) {
  const header = Buffer.alloc(44);
  const byteRate = (sampleRate * channels * bitDepth) / 8;
  const blockAlign = (channels * bitDepth) / 8;
  header.write("RIFF", 0, "ascii");
  header.writeUInt32LE(36 + pcmBuffer.length, 4);
  header.write("WAVE", 8, "ascii");
  header.write("fmt ", 12, "ascii");
  header.writeUInt32LE(16, 16);
  header.writeUInt16LE(1, 20); // PCM
  header.writeUInt16LE(channels, 22);
  header.writeUInt32LE(sampleRate, 24);
  header.writeUInt32LE(byteRate, 28);
  header.writeUInt16LE(blockAlign, 32);
  header.writeUInt16LE(bitDepth, 34);
  header.write("data", 36, "ascii");
  header.writeUInt32LE(pcmBuffer.length, 40);
  return Buffer.concat([header, pcmBuffer]);
}

function normalizeAndEncodeMp3(rawBuffer, mimeType, outPath, bitrate) {
  const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), "yut-tts-"));
  try {
    let inputBuffer = rawBuffer;
    let ext = ".wav";
    if (mimeType.includes("mp3") || mimeType.includes("mpeg")) {
      ext = ".mp3";
    } else if (mimeType.includes("l16") || mimeType.includes("pcm")) {
      // If headerless PCM ever arrives, wrap as 24kHz mono WAV
      const isRiff = rawBuffer.subarray(0, 4).toString("ascii") === "RIFF";
      inputBuffer = isRiff ? rawBuffer : wrapRawPcmAsWav(rawBuffer, 24000);
      ext = ".wav";
    }

    const inFile = path.join(tmpDir, `input${ext}`);
    const trimmedFile = path.join(tmpDir, "trimmed.wav");
    fs.writeFileSync(inFile, inputBuffer);

    // Pass 1: Trim leading/trailing silence (also cleans Gemini 3.8 tail artifacts),
    // add gentle 4ms fade-in + 18ms tail pad, and loudness-normalize to -16 LUFS.
    const trimFilter = [
      "highpass=f=70",
      "silenceremove=start_periods=1:start_duration=0:start_threshold=-40dB:detection=peak",
      "areverse",
      "silenceremove=start_periods=1:start_duration=0:start_threshold=-40dB:detection=peak",
      "areverse",
      "afade=t=in:st=0:d=0.004",
      "apad=pad_dur=0.04",
    ].join(",");

    const p1 = spawnSync(
      "ffmpeg",
      ["-y", "-loglevel", "error", "-i", inFile, "-af", trimFilter, "-ac", "1", "-ar", "24000", trimmedFile],
      { encoding: "utf8" }
    );
    if (p1.status !== 0) {
      throw new Error(`ffmpeg trim pass failed: ${p1.stderr}`);
    }

    // Measure trimmed duration so we can apply a clean 20ms tail fade-out + loudnorm
    const probe = spawnSync(
      "ffprobe",
      [
        "-v", "error",
        "-show_entries", "format=duration",
        "-of", "default=noprint_wrappers=1:nokey=1",
        trimmedFile,
      ],
      { encoding: "utf8" }
    );
    const durSec = parseFloat((probe.stdout || "").trim());
    const fadeOutStart = Number.isFinite(durSec) && durSec > 0.08 ? (durSec - 0.025).toFixed(3) : null;

    // Pass 2: Loudness normalize + clean tail fade + compact mono MP3 (48k default)
    const encodeFilters = [
      "loudnorm=I=-16:TP=-1.5:LRA=11",
      ...(fadeOutStart ? [`afade=t=out:st=${fadeOutStart}:d=0.025`] : []),
    ].join(",");

    const p2 = spawnSync(
      "ffmpeg",
      [
        "-y",
        "-loglevel", "error",
        "-i", trimmedFile,
        "-af", encodeFilters,
        "-ac", "1",
        "-ar", "24000",
        "-c:a", "libmp3lame",
        "-b:a", bitrate,
        "-write_xing", "0",
        outPath,
      ],
      { encoding: "utf8" }
    );
    if (p2.status !== 0) {
      throw new Error(`ffmpeg encode pass failed: ${p2.stderr}`);
    }
  } finally {
    fs.rmSync(tmpDir, { recursive: true, force: true });
  }
}

// ============================================================================
// MAIN RUNNER
// ============================================================================
function collectJobs(opts) {
  const langs = opts.lang ? [opts.lang] : ["ko", "en"];
  const onlySet = opts.only ? new Set(opts.only) : null;
  const jobs = [];

  for (const lang of langs) {
    const voiceName = lang === "ko" ? opts.voiceKo : opts.voiceEn;
    for (const clip of VOICE_MANIFEST[lang]) {
      const qualified = `${lang}/${clip.id}`;
      if (onlySet && !onlySet.has(clip.id) && !onlySet.has(qualified)) {
        continue;
      }
      const outPath = path.join(VOICES_DIR, lang, `${clip.id}.mp3`);
      jobs.push({ lang, voiceName, clip, outPath });
    }
  }

  if (onlySet && jobs.length === 0) {
    const validIds = VOICE_MANIFEST.ko.map((c) => c.id).join(", ");
    throw new Error(
      `No clips matched --only ${[...onlySet].join(",")}.\nValid clip IDs: ${validIds}`
    );
  }
  return jobs;
}

function measureTotalAssetBytes() {
  let total = 0;
  let count = 0;
  for (const lang of ["ko", "en"]) {
    const dir = path.join(VOICES_DIR, lang);
    if (!fs.existsSync(dir)) continue;
    for (const entry of fs.readdirSync(dir)) {
      if (!entry.endsWith(".mp3")) continue;
      total += fs.statSync(path.join(dir, entry)).size;
      count++;
    }
  }
  return { total, count };
}

async function main() {
  loadDotEnvIfPresent();
  const opts = parseArgs(process.argv.slice(2));
  if (opts.help) {
    printUsage();
    return;
  }

  const hasFfmpeg = checkFfmpegAvailable();
  const config = loadVertexConfig(opts.model);
  const jobs = collectJobs(opts);

  const authSummary = config.parsedCreds
    ? `${config.parsedCreds.type} (project=${config.projectId || "MISSING"}, location=${config.location})`
    : config.apiKey
      ? "api_key (Vertex AI Express Mode)"
      : "NOT CONFIGURED";

  console.log(`Yut Voice Pack Generator`);
  console.log(`  Model:    ${config.model}`);
  console.log(`  Auth:     ${authSummary}`);
  console.log(`  Voices:   ko=${opts.voiceKo}, en=${opts.voiceEn}`);
  console.log(`  ffmpeg:   ${hasFfmpeg ? `available (mono 24kHz MP3 @ ${opts.bitrate}, trimmed + loudnorm)` : "not found (using direct API MP3 output)"}`);
  console.log(`  Jobs:     ${jobs.length} clip(s)${opts.force ? " [--force]" : ""}`);
  console.log("");

  if (opts.dryRun) {
    for (const job of jobs) {
      const exists = fs.existsSync(job.outPath);
      const action = !exists || opts.force ? "GENERATE" : "SKIP";
      console.log(`  [${action}] ${job.lang}/${job.clip.id}.mp3  (${job.voiceName})  "${job.clip.text}"`);
    }
    return;
  }

  // Validate auth before creating files
  await resolveVertexTarget(config);

  let generated = 0;
  let skipped = 0;

  for (let i = 0; i < jobs.length; i++) {
    const job = jobs[i];
    fs.mkdirSync(path.dirname(job.outPath), { recursive: true });

    if (!opts.force && fs.existsSync(job.outPath) && fs.statSync(job.outPath).size > 256) {
      const kb = (fs.statSync(job.outPath).size / 1024).toFixed(1);
      console.log(`  [${i + 1}/${jobs.length}] SKIP  ${job.lang}/${job.clip.id}.mp3 (${kb} KB)`);
      skipped++;
      continue;
    }

    process.stdout.write(`  [${i + 1}/${jobs.length}] GEN   ${job.lang}/${job.clip.id}.mp3 ("${job.clip.text}")... `);
    const { audioBuffer, mimeType } = await synthesizeClip({
      config,
      clip: job.clip,
      voiceName: job.voiceName,
      requestMp3Directly: !hasFfmpeg,
    });

    if (hasFfmpeg) {
      normalizeAndEncodeMp3(audioBuffer, mimeType, job.outPath, opts.bitrate);
    } else {
      fs.writeFileSync(job.outPath, audioBuffer);
    }

    const kb = (fs.statSync(job.outPath).size / 1024).toFixed(1);
    console.log(`OK (${kb} KB)`);
    generated++;

    // Small pacing delay to be gentle on Vertex AI TTS QPM limits
    if (i < jobs.length - 1) {
      await sleep(250);
    }
  }

  const { total, count } = measureTotalAssetBytes();
  const totalKb = (total / 1024).toFixed(1);
  console.log("");
  console.log(`Done! Generated: ${generated}, Skipped: ${skipped}`);
  console.log(`Total voice pack size: ${totalKb} KB across ${count} MP3 files (${VOICES_DIR})`);
  if (total > 500 * 1024) {
    console.warn(`WARNING: Total size (${totalKb} KB) exceeds 500 KB target. Consider re-running with --bitrate 40k --force.`);
  }
}

const isEntrypoint =
  process.argv[1] && path.resolve(process.argv[1]) === path.resolve(__filename);
if (isEntrypoint) {
  main().catch((err) => {
    console.error(`\nError: ${err instanceof Error ? err.message : String(err)}`);
    process.exit(1);
  });
}
