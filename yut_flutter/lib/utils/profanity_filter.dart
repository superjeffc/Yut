// Zero-dependency username profanity filter (English + leetspeak + Korean).
// Mirrors shared/profanity.js so client validation and server enforcement match.

class ProfanityFilter {
  static const List<String> _substringBlocklist = [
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

  static const Set<String> _exactBlocklist = {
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
  };

  static const Map<String, String> _leetMap = {
    "0": "o",
    "1": "i",
    "3": "e",
    "4": "a",
    "5": "s",
    "7": "t",
    "8": "b",
    "\$": "s",
    "@": "a",
    "!": "i",
  };

  static String _foldLeet(String input) {
    final buf = StringBuffer();
    for (int i = 0; i < input.length; i++) {
      final ch = input[i];
      buf.write(_leetMap[ch] ?? ch);
    }
    return buf.toString();
  }

  static String _collapseRepeats(String input, int maxRepeat) {
    final buf = StringBuffer();
    String prev = "";
    int count = 0;
    for (int i = 0; i < input.length; i++) {
      final ch = input[i];
      if (ch == prev) {
        count++;
        if (count <= maxRepeat) buf.write(ch);
      } else {
        prev = ch;
        count = 1;
        buf.write(ch);
      }
    }
    return buf.toString();
  }

  static bool containsProfanity(String raw) {
    final trimmed = raw.trim().toLowerCase();
    if (trimmed.isEmpty) return false;

    final stripped = trimmed.replaceAll(RegExp(r"[\s_'-]+"), "");
    if (stripped.isEmpty) return false;

    final leet = _foldLeet(stripped);
    final variants = <String>{
      stripped,
      leet,
      _collapseRepeats(stripped, 2),
      _collapseRepeats(leet, 2),
      _collapseRepeats(stripped, 1),
      _collapseRepeats(leet, 1),
    };

    final alphaEdges = stripped.replaceAll(RegExp(r'^\d+|\d+$'), '');
    final exactVariants = <String>{
      ...variants,
      alphaEdges,
      _foldLeet(alphaEdges),
      _collapseRepeats(alphaEdges, 2),
      _collapseRepeats(_foldLeet(alphaEdges), 2),
      _collapseRepeats(alphaEdges, 1),
      _collapseRepeats(_foldLeet(alphaEdges), 1),
    };

    for (final v in exactVariants) {
      if (v.isNotEmpty && _exactBlocklist.contains(v)) return true;
    }

    for (final v in variants) {
      for (final bad in _substringBlocklist) {
        if (v.contains(bad)) return true;
      }
    }

    return false;
  }
}
