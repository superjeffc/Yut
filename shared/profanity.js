// Zero-dependency username profanity filter (English + leetspeak + Korean)
// Designed to block unambiguous profanity/slurs while avoiding Scunthorpe false positives.

const SUBSTRING_BLOCKLIST = [
  // Unambiguous English profanity & compounds
  "fuck",
  "phuck",
  "fvck",
  "fcku",
  "motherf",
  "mothaf",
  "shit",
  "shyt",
  "sh1t",
  "bullsh",
  "dipsh",
  "horsesh",
  "bitch",
  "biatch",
  "cunt",
  "whore",
  "slut",
  "pussy",
  "penis",
  "vagina",
  "dildo",
  "porn",
  "hentai",
  "blowjob",
  "handjob",
  "rimjob",
  "jizz",
  "cumshot",
  "orgasm",
  "masturbat",
  "jerkoff",
  "jackoff",
  "buttplug",
  "titty",
  "titties",
  "boobies",
  "schlong",
  "scrotum",
  "testicle",
  "asshole",
  "arsehole",
  "jackass",
  "dumbass",
  "fatass",
  "smartass",
  "badass",
  "eatass",
  "kissass",
  "dickhead",
  "bigdick",
  "suckdick",
  "cocksuck",
  "bastard",
  "twat",
  "wanker",
  "bellend",
  "bollocks",
  "nobhead",
  "stfu",
  "gtfo",
  "milf",
  "incel",
  // Slurs, hate speech & severe terms
  "nigg",
  "faggot",
  "fagget",
  "retard",
  "kyke",
  "chink",
  "wetback",
  "tranny",
  "nazi",
  "hitler",
  "klux",
  "rapist",
  "molest",
  "pedophil",
  "paedophil",
  "zoophil",
  // Common Korean profanity stems
  "시발",
  "씨발",
  "시팔",
  "씨팔",
  "씨바",
  "ㅅㅂ",
  "ㅆㅂ",
  "병신",
  "ㅂㅅ",
  "개새끼",
  "새끼",
  "지랄",
  "ㅈㄹ",
  "존나",
  "ㅈㄴ",
  "좆",
  "보지",
  "자지",
  "창녀",
  "느금",
  "애미",
  "애비",
  "미친놈",
  "미친년",
  "썅",
  "호로",
];

// Words that are profane on their own (or with trailing/leading numbers like "ass69", "dick123"),
// kept exact-only so benign names like Cassidy, Hancock, Kitten, Hello, Dickens, Fukuda pass.
const EXACT_BLOCKLIST = new Set([
  "anal",
  "anus",
  "arse",
  "ass",
  "asses",
  "balls",
  "ballsack",
  "boner",
  "boob",
  "boobs",
  "btch",
  "chode",
  "clit",
  "clits",
  "cnt",
  "cock",
  "cocks",
  "coon",
  "coons",
  "crap",
  "cum",
  "cums",
  "cumming",
  "damn",
  "dck",
  "dick",
  "dicks",
  "dyke",
  "dykes",
  "fag",
  "fags",
  "fck",
  "fku",
  "fuc",
  "fuk",
  "fuku",
  "fuq",
  "fux",
  "gook",
  "gooks",
  "hell",
  "hoe",
  "hoes",
  "homo",
  "horny",
  "jiz",
  "kike",
  "kkk",
  "kys",
  "lmfao",
  "mofo",
  "nude",
  "nudes",
  "pedo",
  "pedos",
  "pimp",
  "piss",
  "pissed",
  "prick",
  "pube",
  "pubes",
  "rape",
  "raped",
  "semen",
  "sex",
  "sexy",
  "shag",
  "shat",
  "sht",
  "skank",
  "smut",
  "spic",
  "spics",
  "suck",
  "sucks",
  "thot",
  "tit",
  "tits",
  "turd",
  "wank",
  "wtf",
  "xxx",
  "시바",
]);

const LEET_MAP = {
  "0": "o",
  "1": "i",
  "3": "e",
  "4": "a",
  "5": "s",
  "7": "t",
  "8": "b",
  "$": "s",
  "@": "a",
  "!": "i",
};

function foldLeet(str) {
  let out = "";
  for (const ch of str) {
    out += LEET_MAP[ch] ?? ch;
  }
  return out;
}

function collapseRepeats(str, maxRepeat = 1) {
  let out = "";
  let prev = "";
  let count = 0;
  for (const ch of str) {
    if (ch === prev) {
      count++;
      if (count <= maxRepeat) out += ch;
    } else {
      prev = ch;
      count = 1;
      out += ch;
    }
  }
  return out;
}

export function containsProfanity(raw) {
  const trimmed = String(raw || "").trim().toLowerCase();
  if (!trimmed) return false;

  // Strip separators (_, -, ', whitespace)
  const stripped = trimmed.replace(/[\s_'-]+/g, "");
  if (!stripped) return false;

  // Build normalized variants: raw stripped, leetspeak-folded, and repeat-collapsed
  const leet = foldLeet(stripped);
  const variants = new Set([
    stripped,
    leet,
    collapseRepeats(stripped, 2),
    collapseRepeats(leet, 2),
    collapseRepeats(stripped, 1),
    collapseRepeats(leet, 1),
  ]);

  // Also strip leading/trailing digits for exact-match checks (e.g. "dick99" -> "dick", "ass123" -> "ass")
  const alphaOnlyEdges = stripped.replace(/^\d+|\d+$/g, "");
  const exactVariants = new Set([
    ...variants,
    alphaOnlyEdges,
    foldLeet(alphaOnlyEdges),
    collapseRepeats(alphaOnlyEdges, 2),
    collapseRepeats(foldLeet(alphaOnlyEdges), 2),
    collapseRepeats(alphaOnlyEdges, 1),
    collapseRepeats(foldLeet(alphaOnlyEdges), 1),
  ]);

  for (const v of exactVariants) {
    if (v && EXACT_BLOCKLIST.has(v)) return true;
  }

  for (const v of variants) {
    for (const bad of SUBSTRING_BLOCKLIST) {
      if (v.includes(bad)) return true;
    }
  }

  return false;
}
