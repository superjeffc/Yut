import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../utils/profanity_filter.dart';
import '../utils/web_interop.dart';
import 'computer.dart';

class DailyQuest {
  final String id;
  final String title;
  final String description;
  final int target;
  final int rewardCoins;

  const DailyQuest({
    required this.id,
    required this.title,
    required this.description,
    required this.target,
    required this.rewardCoins,
  });
}

enum BoardParticleStyle {
  none,
  bamboo,
  petals,
  autumnLeaves,
  stars,
  aurora,
}

class BoardBackground {
  final String id;
  final String name;
  final String subtitle;
  final int cost;
  final String assetPath;
  final int lineColorValue;
  final double lineOpacity;
  final bool isDarkTheme;
  final int previewAccentValue;
  final BoardParticleStyle particleStyle;

  const BoardBackground({
    required this.id,
    required this.name,
    required this.subtitle,
    required this.cost,
    required this.assetPath,
    required this.lineColorValue,
    required this.lineOpacity,
    required this.isDarkTheme,
    required this.previewAccentValue,
    required this.particleStyle,
  });
}

enum GachaRarity {
  rare,
  epic,
  mythic;

  String get label {
    switch (this) {
      case GachaRarity.rare:
        return "RARE";
      case GachaRarity.epic:
        return "EPIC";
      case GachaRarity.mythic:
        return "MYTHIC";
    }
  }

  int get colorValue {
    switch (this) {
      case GachaRarity.rare:
        return 0xFF38BDF8; // Sky cyan
      case GachaRarity.epic:
        return 0xFFC084FC; // Lavender purple
      case GachaRarity.mythic:
        return 0xFFFBBF24; // Radiant gold
    }
  }

  int get weight {
    switch (this) {
      case GachaRarity.rare:
        return 45;
      case GachaRarity.epic:
        return 35;
      case GachaRarity.mythic:
        return 20;
    }
  }

  int get duplicateRefund {
    switch (this) {
      case GachaRarity.rare:
        return 15;
      case GachaRarity.epic:
        return 18;
      case GachaRarity.mythic:
        return 22;
    }
  }
}

class GachaAnimalInfo {
  final String id;
  final String seriesId;
  final String displayName;
  final String assetPrefix;
  final GachaRarity rarity;
  final String tagline;

  const GachaAnimalInfo({
    required this.id,
    required this.seriesId,
    required this.displayName,
    required this.assetPrefix,
    required this.rarity,
    required this.tagline,
  });

  int get duplicateRefund => rarity.duplicateRefund;
}

enum GachaSeriesIcon {
  sparkle,
  snowflake,
  celebration,
}

class GachaSeries {
  final String id;
  final String name;
  final String shortName;
  final String subtitle;
  final String? badgeLabel;
  final GachaSeriesIcon iconStyle;
  final int pullCost;
  final int softPityStart;
  final int hardPity;
  final DateTime? startsAtUtc;
  final DateTime? endsAtUtc;
  /// Optional 1..12 calendar month for annual recurring limited-time banners
  /// (e.g., 12 = every December from Dec 1 to Jan 1 UTC, 1 = every January).
  final int? recurringMonth;
  final int accentColorValue;
  final int secondaryColorValue;
  final List<GachaAnimalInfo> animals;

  const GachaSeries({
    required this.id,
    required this.name,
    required this.shortName,
    required this.subtitle,
    this.badgeLabel,
    this.iconStyle = GachaSeriesIcon.sparkle,
    this.pullCost = 30,
    this.softPityStart = 7,
    this.hardPity = 10,
    this.startsAtUtc,
    this.endsAtUtc,
    this.recurringMonth,
    required this.accentColorValue,
    required this.secondaryColorValue,
    required this.animals,
  });

  bool get isLimitedTime =>
      startsAtUtc != null || endsAtUtc != null || recurringMonth != null;

  static const List<String> _monthNames = [
    "",
    "January",
    "February",
    "March",
    "April",
    "May",
    "June",
    "July",
    "August",
    "September",
    "October",
    "November",
    "December",
  ];

  String? get recurringMonthName =>
      (recurringMonth != null && recurringMonth! >= 1 && recurringMonth! <= 12)
          ? _monthNames[recurringMonth!]
          : null;

  bool isActiveAt(DateTime nowUtc) {
    final utc = nowUtc.toUtc();
    if (startsAtUtc != null && utc.isBefore(startsAtUtc!)) return false;
    if (endsAtUtc != null && !utc.isBefore(endsAtUtc!)) return false;
    if (recurringMonth != null && utc.month != recurringMonth) return false;
    return true;
  }

  DateTime? activeWindowEndAt(DateTime nowUtc) {
    final utc = nowUtc.toUtc();
    if (recurringMonth != null) {
      if (!isActiveAt(utc)) return null;
      final monthEnd = recurringMonth == 12
          ? DateTime.utc(utc.year + 1, 1, 1)
          : DateTime.utc(utc.year, recurringMonth! + 1, 1);
      if (endsAtUtc != null && endsAtUtc!.isBefore(monthEnd)) {
        return endsAtUtc!;
      }
      return monthEnd;
    }
    return endsAtUtc;
  }

  DateTime? nextWindowStartAt(DateTime nowUtc) {
    final utc = nowUtc.toUtc();
    if (isActiveAt(utc)) return null;
    if (endsAtUtc != null && !utc.isBefore(endsAtUtc!)) return null;
    if (recurringMonth == null) {
      if (startsAtUtc != null && utc.isBefore(startsAtUtc!)) {
        return startsAtUtc;
      }
      return null;
    }
    final anchor = (startsAtUtc != null && utc.isBefore(startsAtUtc!))
        ? startsAtUtc!
        : utc;
    int targetYear = anchor.year;
    if (anchor.month > recurringMonth!) {
      targetYear += 1;
    } else if (anchor.month == recurringMonth!) {
      if (startsAtUtc != null && utc.isBefore(startsAtUtc!)) {
        return startsAtUtc;
      }
      targetYear += 1;
    }
    final candidate = DateTime.utc(targetYear, recurringMonth!, 1);
    if (startsAtUtc != null && candidate.isBefore(startsAtUtc!)) {
      return startsAtUtc;
    }
    if (endsAtUtc != null && !candidate.isBefore(endsAtUtc!)) {
      return null;
    }
    return candidate;
  }

  Duration? remainingAt(DateTime nowUtc) {
    if (!isLimitedTime) return null;
    final utc = nowUtc.toUtc();
    if (recurringMonth != null) {
      final end = activeWindowEndAt(utc);
      if (end == null) return Duration.zero;
      final diff = end.difference(utc);
      return diff.isNegative ? Duration.zero : diff;
    }
    if (endsAtUtc == null) return null;
    final diff = endsAtUtc!.difference(utc);
    return diff.isNegative ? Duration.zero : diff;
  }

  String? formatRemainingAt(DateTime nowUtc) {
    final rem = remainingAt(nowUtc);
    if (rem == null) return null;
    if (rem == Duration.zero) return "Ended";
    if (rem.inDays >= 2) return "${rem.inDays}d left";
    if (rem.inDays == 1) {
      final hrs = rem.inHours % 24;
      return hrs > 0 ? "1d ${hrs}h left" : "1d left";
    }
    if (rem.inHours >= 1) return "${rem.inHours}h left";
    return "< 1h left";
  }

  double getNewAnimalChanceForPull(int pullNumber) {
    if (pullNumber >= hardPity) return 1.0;
    if (pullNumber < softPityStart) return 0.20;
    final span = max(1, hardPity - softPityStart);
    final step = pullNumber - softPityStart;
    if (span == 3) {
      // Exact curve for default 7..10 soft/hard pity: 0.35 -> 0.55 -> 0.75 -> 1.00
      return [0.35, 0.55, 0.75][step.clamp(0, 2)];
    }
    final progress = step / max(1, span - 1);
    return (0.35 + 0.40 * progress).clamp(0.35, 0.85);
  }
}

enum GachaPullOutcome {
  newAnimal,
  duplicateAnimal,
  coinPouch,
}

class GachaPullResult {
  final String seriesId;
  final GachaPullOutcome outcome;
  final GachaAnimalInfo? animal;
  final String? pouchLabel;
  final int coinsSpent;
  final int coinsRefunded;
  final bool triggeredHardPity;
  final bool triggeredSoftPity;
  final int pityAfter;
  final int hardPityLimit;

  const GachaPullResult({
    required this.seriesId,
    required this.outcome,
    this.animal,
    this.pouchLabel,
    required this.coinsSpent,
    required this.coinsRefunded,
    required this.triggeredHardPity,
    required this.triggeredSoftPity,
    required this.pityAfter,
    required this.hardPityLimit,
  });
}

class Shop {
  static final Shop instance = Shop._internal();

  Shop._internal();

  SharedPreferences? _prefs;
  bool _initialized = false;
  final Map<String, dynamic> _fallbackStorage = {};

  static const String defaultGachaSeriesId = "classic_critters";
  static const String holidayGachaSeriesId = "winter_holiday_2026";
  static const String newYearGachaSeriesId = "new_year_january";
  static const int gachaPullCost = 30;
  static const int gachaSoftPityStart = 7;
  static const int gachaHardPity = 10;

  static const Map<String, String> shopAnimalTaglines = {
    "Seal": "Friendly whiskered starter ready to splash across the board",
    "Penguin": "Waddling snowy starter always dressed for a cozy match",
    "Rabbit": "Bouncy cotton-tail hopper built for speedy shortcuts",
    "Bird": "Cheerful little songbird chirping for extra Yut rolls",
    "Hedgehog": "Spiky tiny adventurer with a soft and sunny heart",
    "Cat": "Curious purring tactician eyeing every corner shortcut",
    "Fennec-Fox": "Big-eared desert buddy who hears lucky rolls coming",
    "Otter": "Playful riverside friend gliding smoothly toward the finish",
    "Polar-Bear": "Gentle snow giant strolling calmly to victory",
    "Shiba": "Loyal golden pup with peak confidence and curled tail",
    "Leopard": "Sleek spotted sprinter pouncing on bold captures",
    "Panda": "Chill bamboo snacker rolling Yut without breaking a sweat",
    "Husky": "Energetic snow-sled champion howling for a Mo (+5)",
    "Red-Panda": "Fluffy cinnamon acrobat with a striped lucky tail",
    "Capybara": "Unbothered zen master balancing a tiny citrus on its head",
  };

  final Map<String, int> costs = {
    "Seal": 0,
    "Penguin": 0,
    "Rabbit": 35,
    "Bird": 35,
    "Hedgehog": 45,
    "Cat": 50,
    "Fennec-Fox": 65,
    "Otter": 80,
    "Polar-Bear": 110,
    "Shiba": 130,
    "Leopard": 150,
    "Panda": 180,
    "Husky": 220,
    "Red-Panda": 260,
    "Capybara": 320,
  };

  /// Extensible multi-series Gacha catalog supporting both permanent series
  /// and time-bounded limited-time seasonal/event banners.
  static final List<GachaSeries> gachaSeriesCatalog = [
    const GachaSeries(
      id: defaultGachaSeriesId,
      name: "Critter Capsule",
      shortName: "Critters",
      subtitle: "Permanent Series • 6 Cozy Exclusives",
      pullCost: 30,
      softPityStart: 7,
      hardPity: 10,
      accentColorValue: 0xFFFB7185,
      secondaryColorValue: 0xFFFDE68A,
      animals: [
        GachaAnimalInfo(
          id: "Axolotl",
          seriesId: defaultGachaSeriesId,
          displayName: "Axolotl",
          assetPrefix: "axolotl",
          rarity: GachaRarity.rare,
          tagline: "Always smiling with fluffy pink gills",
        ),
        GachaAnimalInfo(
          id: "Corgi",
          seriesId: defaultGachaSeriesId,
          displayName: "Corgi",
          assetPrefix: "corgi",
          rarity: GachaRarity.rare,
          tagline: "Tiny paws, big perky ears, maximum loaf",
        ),
        GachaAnimalInfo(
          id: "Quokka",
          seriesId: defaultGachaSeriesId,
          displayName: "Quokka",
          assetPrefix: "quokka",
          rarity: GachaRarity.epic,
          tagline: "The happiest little leaf-muncher on earth",
        ),
        GachaAnimalInfo(
          id: "Tanuki",
          seriesId: defaultGachaSeriesId,
          displayName: "Tanuki",
          assetPrefix: "tanuki",
          rarity: GachaRarity.epic,
          tagline: "Mischievous woodland trickster with a lucky leaf",
        ),
        GachaAnimalInfo(
          id: "Sea-Bunny",
          seriesId: defaultGachaSeriesId,
          displayName: "Sea Bunny",
          assetPrefix: "seabunny",
          rarity: GachaRarity.mythic,
          tagline: "Fluffy ocean cloud sprite with polka dots",
        ),
        GachaAnimalInfo(
          id: "Baby-Dragon",
          seriesId: defaultGachaSeriesId,
          displayName: "Baby Dragon",
          assetPrefix: "babydragon",
          rarity: GachaRarity.mythic,
          tagline: "Mint-jade hatchling bringing Yut luck",
        ),
      ],
    ),
    GachaSeries(
      id: holidayGachaSeriesId,
      name: "Winter Holiday Capsule",
      shortName: "Holiday",
      subtitle: "Limited-Time December Series • Keep Forever!",
      badgeLabel: "HOLIDAY",
      iconStyle: GachaSeriesIcon.snowflake,
      pullCost: 30,
      softPityStart: 7,
      hardPity: 10,
      startsAtUtc: DateTime.utc(2026, 12, 11, 0, 0),
      recurringMonth: 12,
      accentColorValue: 0xFFE11D48,
      secondaryColorValue: 0xFF34D399,
      animals: const [
        GachaAnimalInfo(
          id: "Reindeer",
          seriesId: holidayGachaSeriesId,
          displayName: "Reindeer",
          assetPrefix: "reindeer",
          rarity: GachaRarity.rare,
          tagline: "Rosy-nosed reindeer wrapped in a cozy scarf",
        ),
        GachaAnimalInfo(
          id: "Snow-Owl",
          seriesId: holidayGachaSeriesId,
          displayName: "Snow Owl",
          assetPrefix: "snowowl",
          rarity: GachaRarity.rare,
          tagline: "Fluffy winter owl wearing a festive Santa hat",
        ),
        GachaAnimalInfo(
          id: "Ginger-Bear",
          seriesId: holidayGachaSeriesId,
          displayName: "Ginger Bear",
          assetPrefix: "gingerbear",
          rarity: GachaRarity.epic,
          tagline: "Sweet gingerbread bear with fresh icing trim",
        ),
        GachaAnimalInfo(
          id: "Festive-Cat",
          seriesId: holidayGachaSeriesId,
          displayName: "Festive Cat",
          assetPrefix: "festivecat",
          rarity: GachaRarity.epic,
          tagline: "Cozy kitten bundled in a knitted holiday sweater",
        ),
        GachaAnimalInfo(
          id: "Arctic-Fox",
          seriesId: holidayGachaSeriesId,
          displayName: "Arctic Fox",
          assetPrefix: "arcticfox",
          rarity: GachaRarity.mythic,
          tagline: "Snowy winter fox crowned with holly & gold",
        ),
        GachaAnimalInfo(
          id: "Snow-Bunny",
          seriesId: holidayGachaSeriesId,
          displayName: "Snow Bunny",
          assetPrefix: "snowbunny",
          rarity: GachaRarity.mythic,
          tagline: "Frosty holiday bunny in a tiny snowman top hat",
        ),
      ],
    ),
    GachaSeries(
      id: newYearGachaSeriesId,
      name: "New Year Capsule",
      shortName: "New Year",
      subtitle: "Limited-Time January Series • Keep Forever!",
      badgeLabel: "NEW YEAR",
      iconStyle: GachaSeriesIcon.celebration,
      pullCost: 30,
      softPityStart: 7,
      hardPity: 10,
      startsAtUtc: DateTime.utc(2027, 1, 1, 0, 0),
      recurringMonth: 1,
      accentColorValue: 0xFFD97706,
      secondaryColorValue: 0xFFFDE68A,
      animals: const [
        GachaAnimalInfo(
          id: "Snow-Monkey",
          seriesId: newYearGachaSeriesId,
          displayName: "Snow Monkey",
          assetPrefix: "snowmonkey",
          rarity: GachaRarity.rare,
          tagline: "Rosy-cheeked winter macaque relaxing with a warm spa towel",
        ),
        GachaAnimalInfo(
          id: "Lucky-Magpie",
          seriesId: newYearGachaSeriesId,
          displayName: "Lucky Magpie",
          assetPrefix: "luckymagpie",
          rarity: GachaRarity.rare,
          tagline: "Cheerful Korean New Year magpie bringing lucky news",
        ),
        GachaAnimalInfo(
          id: "Hanbok-Tiger",
          seriesId: newYearGachaSeriesId,
          displayName: "Hanbok Tiger",
          assetPrefix: "hanboktiger",
          rarity: GachaRarity.epic,
          tagline: "Playful Korean tiger cub dressed in festive New Year silk",
        ),
        GachaAnimalInfo(
          id: "Red-Crane",
          seriesId: newYearGachaSeriesId,
          displayName: "Red Crane",
          assetPrefix: "redcrane",
          rarity: GachaRarity.epic,
          tagline: "Graceful snowy crane carrying a golden New Year charm",
        ),
        GachaAnimalInfo(
          id: "Lucky-Lamb",
          seriesId: newYearGachaSeriesId,
          displayName: "Lucky Lamb",
          assetPrefix: "luckylamb",
          rarity: GachaRarity.mythic,
          tagline: "Cloud-soft golden-horned lamb bearing a lucky fortune pouch",
        ),
        GachaAnimalInfo(
          id: "Golden-Lion",
          seriesId: newYearGachaSeriesId,
          displayName: "Golden Lion",
          assetPrefix: "goldenlion",
          rarity: GachaRarity.mythic,
          tagline: "Festive New Year lion cub bringing prosperity & bold rolls",
        ),
      ],
    ),
  ];

  static List<GachaAnimalInfo> get gachaAnimals =>
      gachaSeriesCatalog.expand((s) => s.animals).toList(growable: false);

  static const List<BoardBackground> boardBackgrounds = [
    BoardBackground(
      id: "classic_snow",
      name: "Classic Snow",
      subtitle: "Crisp winter frost • Default board",
      cost: 0,
      assetPath: "assets/images/board_clear.png",
      lineColorValue: 0xFF1F6B7E,
      lineOpacity: 0.50,
      isDarkTheme: false,
      previewAccentValue: 0xFF56AFC1,
      particleStyle: BoardParticleStyle.none,
    ),
    BoardBackground(
      id: "hanok_wood",
      name: "Cozy Hanok Wood",
      subtitle: "Warm Korean timber & sunlit hanji",
      cost: 60,
      assetPath: "assets/images/bg_hanok_wood.jpg",
      lineColorValue: 0xFF6B4226,
      lineOpacity: 0.58,
      isDarkTheme: false,
      previewAccentValue: 0xFFD4A373,
      particleStyle: BoardParticleStyle.none,
    ),
    BoardBackground(
      id: "bamboo_meadow",
      name: "Bamboo Meadow",
      subtitle: "Calm jade courtyard • Drifting leaves",
      cost: 90,
      assetPath: "assets/images/bg_bamboo_meadow.jpg",
      lineColorValue: 0xFF225B45,
      lineOpacity: 0.55,
      isDarkTheme: false,
      previewAccentValue: 0xFF6BBF8A,
      particleStyle: BoardParticleStyle.bamboo,
    ),
    BoardBackground(
      id: "sakura_garden",
      name: "Sakura Garden",
      subtitle: "Spring courtyard • Falling petals",
      cost: 120,
      assetPath: "assets/images/bg_sakura_garden.jpg",
      lineColorValue: 0xFF8C3B5E,
      lineOpacity: 0.52,
      isDarkTheme: false,
      previewAccentValue: 0xFFF497B6,
      particleStyle: BoardParticleStyle.petals,
    ),
    BoardBackground(
      id: "autumn_maple",
      name: "Autumn Maple",
      subtitle: "Korean danpung eaves • Falling leaves",
      cost: 150,
      assetPath: "assets/images/bg_autumn_maple.jpg",
      lineColorValue: 0xFF7B311B,
      lineOpacity: 0.56,
      isDarkTheme: false,
      previewAccentValue: 0xFFE67E22,
      particleStyle: BoardParticleStyle.autumnLeaves,
    ),
    BoardBackground(
      id: "sunset_beach",
      name: "Sunset Beach",
      subtitle: "Warm golden sand & turquoise tide",
      cost: 180,
      assetPath: "assets/images/bg_sunset_beach.jpg",
      lineColorValue: 0xFF1D6A7D,
      lineOpacity: 0.55,
      isDarkTheme: false,
      previewAccentValue: 0xFF4ECDC4,
      particleStyle: BoardParticleStyle.none,
    ),
    BoardBackground(
      id: "starry_midnight",
      name: "Starry Midnight",
      subtitle: "Crescent moon sky • Twinkling stars",
      cost: 220,
      assetPath: "assets/images/bg_starry_midnight.jpg",
      lineColorValue: 0xFFC5E4FF,
      lineOpacity: 0.72,
      isDarkTheme: true,
      previewAccentValue: 0xFF7FA6EE,
      particleStyle: BoardParticleStyle.stars,
    ),
    BoardBackground(
      id: "northern_aurora",
      name: "Northern Aurora",
      subtitle: "Polar night ribbons • Shimmering glow",
      cost: 280,
      assetPath: "assets/images/bg_northern_aurora.jpg",
      lineColorValue: 0xFF9DF7DE,
      lineOpacity: 0.74,
      isDarkTheme: true,
      previewAccentValue: 0xFF6EE7B7,
      particleStyle: BoardParticleStyle.aurora,
    ),
  ];

  final Map<String, String> assetPrefixes = {
    "Seal": "seal",
    "Penguin": "penguin",
    "Rabbit": "rabbit",
    "Bird": "bird",
    "Hedgehog": "hedgehog",
    "Cat": "cat",
    "Fennec-Fox": "fennecfox",
    "Otter": "otter",
    "Polar-Bear": "polarbear",
    "Shiba": "shiba",
    "Leopard": "leopard",
    "Panda": "panda",
    "Husky": "husky",
    "Red-Panda": "redpanda",
    "Capybara": "capybara",
    // Gacha-exclusive cute animals (Classic Critters)
    "Axolotl": "axolotl",
    "Corgi": "corgi",
    "Quokka": "quokka",
    "Tanuki": "tanuki",
    "Sea-Bunny": "seabunny",
    "Baby-Dragon": "babydragon",
    // Gacha-exclusive cute animals (Winter Holiday — December Recurring)
    "Reindeer": "reindeer",
    "Snow-Owl": "snowowl",
    "Ginger-Bear": "gingerbear",
    "Festive-Cat": "festivecat",
    "Arctic-Fox": "arcticfox",
    "Snow-Bunny": "snowbunny",
    // Gacha-exclusive cute animals (New Year — January Recurring)
    "Snow-Monkey": "snowmonkey",
    "Lucky-Magpie": "luckymagpie",
    "Hanbok-Tiger": "hanboktiger",
    "Red-Crane": "redcrane",
    "Lucky-Lamb": "luckylamb",
    "Golden-Lion": "goldenlion",
  };

  static const List<DailyQuest> dailyQuests = [
    DailyQuest(
      id: "play_matches",
      title: "Warm-Up Player",
      description: "Finish 2 matches in any mode",
      target: 2,
      rewardCoins: 8,
    ),
    DailyQuest(
      id: "captures",
      title: "Tactical Striker",
      description: "Capture 3 opponent pieces",
      target: 3,
      rewardCoins: 10,
    ),
    DailyQuest(
      id: "bonus_rolls",
      title: "Lucky Thrower",
      description: "Roll Yut (+4) or Mo (+5) twice",
      target: 2,
      rewardCoins: 10,
    ),
    DailyQuest(
      id: "hard_or_online",
      title: "Challenger",
      description: "Win vs. Hard AI or finish an Online/Friend match",
      target: 1,
      rewardCoins: 15,
    ),
  ];

  String playerAnimals = "Seal Penguin";
  String lastSavedAnimals = "Seal Penguin";

  Future<void> initializeShop() async {
    if (_initialized) return;
    try {
      _prefs = await SharedPreferences.getInstance().timeout(
        const Duration(milliseconds: 1500),
        onTimeout: () => throw TimeoutException("SharedPreferences timed out"),
      );

      if (_prefs!.getInt("Seal") == null) _prefs!.setInt("Seal", 1);
      if (_prefs!.getInt("Penguin") == null) _prefs!.setInt("Penguin", 1);
      if (_prefs!.getInt("coins") == null) _prefs!.setInt("coins", 0);
      if (_prefs!.getString("guest_player_id") == null) {
        final rand = Random();
        final id = "guest_${DateTime.now().millisecondsSinceEpoch}_${rand.nextInt(99999)}";
        _prefs!.setString("guest_player_id", id);
      }

      // Clean up any legacy Google account keys from older app versions,
      // preserving only the user's first name locally if they haven't set one.
      final legacyLinkedName = _prefs!.getString("linked_name");
      final existingGuestName = _prefs!.getString("guest_display_name");
      if ((existingGuestName == null || existingGuestName.trim().isEmpty) &&
          legacyLinkedName != null &&
          legacyLinkedName.trim().isNotEmpty) {
        final firstName = sanitizeFirstName(legacyLinkedName);
        if (firstName.isNotEmpty) {
          _prefs!.setString("guest_display_name", firstName);
        }
      }
      _prefs!.remove("linked_email");
      _prefs!.remove("linked_name");
      _prefs!.remove("linked_token");

      playerAnimals = _prefs!.getString("animals") ?? "Seal Penguin";
      lastSavedAnimals = playerAnimals;
    } catch (e) {
      playerAnimals = "Seal Penguin";
      lastSavedAnimals = playerAnimals;
      _fallbackStorage["Seal"] = 1;
      _fallbackStorage["Penguin"] = 1;
      _fallbackStorage["coins"] = 999;
      _fallbackStorage["guest_player_id"] =
          "guest_${DateTime.now().millisecondsSinceEpoch}_${Random().nextInt(99999)}";
    } finally {
      _initialized = true;
      _ensureDailyQuestDate();
    }
  }

  // ============================================================================
  // ASSET HELPERS
  // ============================================================================
  String getImagePath(String animal, int stackValue) {
    String prefix = assetPrefixes[animal] ?? "seal";
    return "assets/images/${prefix}${stackValue}jump1.png";
  }

  List<String> getJumpFrames(String animal, int stackValue) {
    String prefix = assetPrefixes[animal] ?? "seal";
    return [
      "assets/images/${prefix}${stackValue}jump1.png",
      "assets/images/${prefix}${stackValue}jump2.png",
      "assets/images/${prefix}${stackValue}jump3.png",
      "assets/images/${prefix}${stackValue}jump2.png",
    ];
  }

  String getGoalImagePath(String animal) {
    String prefix = assetPrefixes[animal] ?? "seal";
    return "assets/images/${prefix}_goal.png";
  }

  String getIconImagePath(String animal) {
    String prefix = assetPrefixes[animal] ?? "seal";
    return "assets/images/${prefix}_icon.png";
  }

  // ============================================================================
  // STORAGE HELPERS
  // ============================================================================
  int _getInt(String key, [int defaultVal = 0]) {
    if (_prefs != null) {
      try {
        return _prefs!.getInt(key) ?? defaultVal;
      } catch (_) {}
    }
    return _fallbackStorage[key] as int? ?? defaultVal;
  }

  void _setInt(String key, int val) {
    _fallbackStorage[key] = val;
    if (_prefs != null) {
      try {
        _prefs!.setInt(key, val);
      } catch (_) {}
    }
  }

  bool _getBool(String key, [bool defaultVal = false]) {
    if (_prefs != null) {
      try {
        return _prefs!.getBool(key) ?? defaultVal;
      } catch (_) {}
    }
    return _fallbackStorage[key] as bool? ?? defaultVal;
  }

  void _setBool(String key, bool val) {
    _fallbackStorage[key] = val;
    if (_prefs != null) {
      try {
        _prefs!.setBool(key, val);
      } catch (_) {}
    }
  }

  String? _getString(String key) {
    if (_prefs != null) {
      try {
        return _prefs!.getString(key);
      } catch (_) {}
    }
    return _fallbackStorage[key] as String?;
  }

  void _setString(String key, String val) {
    _fallbackStorage[key] = val;
    if (_prefs != null) {
      try {
        _prefs!.setString(key, val);
      } catch (_) {}
    }
  }

  // ============================================================================
  // PLAYER IDENTITY & PREFERENCES (LOCAL ONLY, FIRST NAME ONLY)
  // ============================================================================
  static String? validateUsername(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return "Please enter a username.";
    if (trimmed.contains('@')) return "Please don't use an email address.";
    final firstWord = trimmed.split(RegExp(r'\s+')).first;
    final cleaned = firstWord.replaceAll(
      RegExp(r"[^\p{L}\p{N}_'-]", unicode: true),
      "",
    );
    if (cleaned.isEmpty) return "Use letters or numbers for your username.";
    if (ProfanityFilter.containsProfanity(trimmed) ||
        ProfanityFilter.containsProfanity(cleaned)) {
      return "Please choose a different username.";
    }
    return null;
  }

  static String sanitizeFirstName(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty || trimmed.contains('@')) return "";
    final legacyPlayer = RegExp(r'^Player\s+(\d{1,6})$', caseSensitive: false)
        .firstMatch(trimmed);
    if (legacyPlayer != null) {
      return "Player${legacyPlayer.group(1)}";
    }
    final firstWord = trimmed.split(RegExp(r'\s+')).first;
    final cleaned = firstWord.replaceAll(
      RegExp(r"[^\p{L}\p{N}_'-]", unicode: true),
      "",
    );
    if (cleaned.isEmpty ||
        ProfanityFilter.containsProfanity(trimmed) ||
        ProfanityFilter.containsProfanity(cleaned)) {
      return "";
    }
    return cleaned.length > 16 ? cleaned.substring(0, 16) : cleaned;
  }

  String getPlayerId() {
    String? guestId = _getString("guest_player_id");
    if (guestId == null || guestId.isEmpty) {
      guestId = "guest_${DateTime.now().millisecondsSinceEpoch}_${Random().nextInt(99999)}";
      _setString("guest_player_id", guestId);
    }
    return guestId;
  }

  bool hasCustomFirstName() =>
      sanitizeFirstName(_getString("guest_display_name") ?? "").isNotEmpty;

  String getDisplayName() {
    final custom = sanitizeFirstName(_getString("guest_display_name") ?? "");
    if (custom.isNotEmpty) return custom;
    final pid = getPlayerId();
    final suffix = pid.length >= 4 ? pid.substring(pid.length - 4) : "1000";
    return "Player$suffix";
  }

  String setFirstName(String name) {
    final clean = sanitizeFirstName(name);
    if (clean.isNotEmpty) {
      _setString("guest_display_name", clean);
      syncWithCloud(preferLocalProfile: true);
    }
    return getDisplayName();
  }

  void setGuestDisplayName(String name) {
    setFirstName(name);
  }

  bool getSoundEnabled() => _getBool("sound", true);
  void setSoundEnabled(bool enabled) => _setBool("sound", enabled);

  bool getSfxEnabled() => _getBool("sfx_enabled", true);
  void setSfxEnabled(bool enabled) => _setBool("sfx_enabled", enabled);

  bool getVoiceEnabled() => _getBool("voice_enabled", true);
  void setVoiceEnabled(bool enabled) => _setBool("voice_enabled", enabled);

  String getVoiceLang() {
    final saved = _getString("voice_lang");
    if (saved == "en" || saved == "ko") return saved!;
    return "ko";
  }

  void setVoiceLang(String lang) {
    final normalized = (lang == "en") ? "en" : "ko";
    _setString("voice_lang", normalized);
  }

  bool isFastMode() => _getBool("fast_mode", false);
  void setFastMode(bool fast) => _setBool("fast_mode", fast);

  AiDifficulty getPreferredAiDifficulty() =>
      AiDifficulty.fromName(_getString("ai_difficulty"));
  void setPreferredAiDifficulty(AiDifficulty diff) =>
      _setString("ai_difficulty", diff.name);

  // ============================================================================
  // COINS & AVATARS
  // ============================================================================
  int getCoins() => _getInt("coins", 0);

  void addCoins(int amount, {bool sync = true}) {
    int newValue = getCoins() + amount;
    _setInt("coins", newValue);
    if (sync) {
      syncWithCloud();
    }
  }

  List<String> get allAnimals => [
        ...costs.keys,
        ...gachaAnimals.map((g) => g.id),
      ];

  bool isGachaExclusive(String animal) =>
      gachaAnimals.any((g) => g.id == animal);

  GachaAnimalInfo? getGachaAnimalInfo(String animal) {
    for (final g in gachaAnimals) {
      if (g.id == animal) return g;
    }
    return null;
  }

  String getAnimalDisplayName(String animal) {
    final gacha = getGachaAnimalInfo(animal);
    if (gacha != null) return gacha.displayName;
    return animal.replaceAll("-", " ");
  }

  String getAnimalTagline(String animal) {
    final gacha = getGachaAnimalInfo(animal);
    if (gacha != null) return gacha.tagline;
    return shopAnimalTaglines[animal] ??
        "Adorable Yut Nori companion ready for the board";
  }

  bool isUnlocked(String animal) {
    if ((costs[animal] ?? -1) == 0) return true;
    return _getInt(animal, 0) != 0;
  }

  bool makePurchase(String animal) {
    if (!costs.containsKey(animal)) return false;
    int cost = costs[animal]!;
    int coins = getCoins();

    if (coins >= cost && !isUnlocked(animal)) {
      _setInt(animal, 1);
      _setInt("coins", coins - cost);
      syncWithCloud(coinsSpent: true);
      return true;
    }
    return false;
  }

  List<String> getLockedAvatars() =>
      costs.keys.where((animal) => !isUnlocked(animal)).toList();

  List<String> getUnlockedAvatars() =>
      allAnimals.where((animal) => isUnlocked(animal)).toList();

  // ============================================================================
  // BOARD BACKGROUNDS
  // ============================================================================
  static BoardBackground getBackgroundById(String id) {
    for (final bg in boardBackgrounds) {
      if (bg.id == id) return bg;
    }
    return boardBackgrounds.first;
  }

  bool isBackgroundUnlocked(String bgId) {
    final bg = getBackgroundById(bgId);
    if (bg.id != bgId) return false;
    if (bg.cost == 0) return true;
    return _getInt("bg_unlocked_$bgId", 0) != 0;
  }

  List<String> getUnlockedBackgroundIds() => boardBackgrounds
      .where((bg) => isBackgroundUnlocked(bg.id))
      .map((bg) => bg.id)
      .toList();

  String getSelectedBackgroundId() {
    final saved = _getString("selected_background") ?? "classic_snow";
    if (isBackgroundUnlocked(saved)) return saved;
    return "classic_snow";
  }

  BoardBackground getSelectedBackground() =>
      getBackgroundById(getSelectedBackgroundId());

  void selectBackground(String bgId) {
    if (!isBackgroundUnlocked(bgId)) return;
    _setString("selected_background", bgId);
    syncWithCloud(preferLocalProfile: true);
  }

  bool purchaseBackground(String bgId, {bool autoEquip = true}) {
    final bg = getBackgroundById(bgId);
    if (bg.id != bgId) return false;
    if (isBackgroundUnlocked(bgId)) return false;
    final coins = getCoins();
    if (coins < bg.cost) return false;

    _setInt("bg_unlocked_$bgId", 1);
    _setInt("coins", coins - bg.cost);
    if (autoEquip) {
      _setString("selected_background", bgId);
    }
    syncWithCloud(coinsSpent: true, preferLocalProfile: true);
    return true;
  }

  // ============================================================================
  // MULTI-SERIES & LIMITED-TIME GACHA CAPSULE MACHINE
  // ============================================================================
  static GachaSeries? getGachaSeriesById(String seriesId) {
    for (final s in gachaSeriesCatalog) {
      if (s.id == seriesId) return s;
    }
    return null;
  }

  List<GachaSeries> getActiveGachaSeries({DateTime? now}) {
    final nowUtc = (now ?? DateTime.now()).toUtc();
    return gachaSeriesCatalog.where((s) => s.isActiveAt(nowUtc)).toList();
  }

  bool isGachaSeriesActive(String seriesId, {DateTime? now}) {
    final series = getGachaSeriesById(seriesId);
    if (series == null) return false;
    return series.isActiveAt((now ?? DateTime.now()).toUtc());
  }

  bool hasActiveLimitedGachaEvent({DateTime? now}) =>
      getActiveLimitedEventBadge(now: now) != null;

  String? getActiveLimitedEventBadge({DateTime? now}) {
    final nowUtc = (now ?? DateTime.now()).toUtc();
    for (final s in gachaSeriesCatalog) {
      if (s.isLimitedTime &&
          s.isActiveAt(nowUtc) &&
          !isGachaComplete(seriesId: s.id)) {
        return s.badgeLabel ?? "EVENT";
      }
    }
    return null;
  }

  String _pityKey(String seriesId) =>
      seriesId == defaultGachaSeriesId ? "gacha_pity" : "gacha_pity_$seriesId";

  String _pullsKey(String seriesId) => seriesId == defaultGachaSeriesId
      ? "gacha_total_pulls"
      : "gacha_total_pulls_$seriesId";

  int getGachaPity({String seriesId = defaultGachaSeriesId}) {
    final series = getGachaSeriesById(seriesId);
    final limit = (series?.hardPity ?? gachaHardPity) - 1;
    return _getInt(_pityKey(seriesId), 0).clamp(0, max(0, limit));
  }

  int getGachaTotalPulls({String seriesId = defaultGachaSeriesId}) =>
      _getInt(_pullsKey(seriesId), 0);

  List<GachaAnimalInfo> getUnlockedGachaAnimals({String? seriesId}) {
    final pool = seriesId == null
        ? gachaAnimals
        : (getGachaSeriesById(seriesId)?.animals ?? const <GachaAnimalInfo>[]);
    return pool.where((g) => isUnlocked(g.id)).toList();
  }

  List<GachaAnimalInfo> getUnownedGachaAnimals({String? seriesId}) {
    final pool = seriesId == null
        ? gachaAnimals
        : (getGachaSeriesById(seriesId)?.animals ?? const <GachaAnimalInfo>[]);
    return pool.where((g) => !isUnlocked(g.id)).toList();
  }

  bool isGachaComplete({String seriesId = defaultGachaSeriesId}) =>
      getUnownedGachaAnimals(seriesId: seriesId).isEmpty;

  static double getNewAnimalChanceForPull(int pullNumber) {
    return gachaSeriesCatalog.first.getNewAnimalChanceForPull(pullNumber);
  }

  double getNextGachaNewAnimalChance({String seriesId = defaultGachaSeriesId}) {
    final series = getGachaSeriesById(seriesId);
    if (series == null || isGachaComplete(seriesId: seriesId)) return 0.0;
    return series.getNewAnimalChanceForPull(getGachaPity(seriesId: seriesId) + 1);
  }

  bool isSoftPityActive({String seriesId = defaultGachaSeriesId}) {
    final series = getGachaSeriesById(seriesId);
    if (series == null || isGachaComplete(seriesId: seriesId)) return false;
    return (getGachaPity(seriesId: seriesId) + 1) >= series.softPityStart;
  }

  bool isNextPullHardPity({String seriesId = defaultGachaSeriesId}) {
    final series = getGachaSeriesById(seriesId);
    if (series == null || isGachaComplete(seriesId: seriesId)) return false;
    return (getGachaPity(seriesId: seriesId) + 1) >= series.hardPity;
  }

  GachaPullResult? pullGacha({
    String seriesId = defaultGachaSeriesId,
    Random? rng,
    DateTime? now,
  }) {
    final series = getGachaSeriesById(seriesId);
    if (series == null) return null;
    if (!series.isActiveAt((now ?? DateTime.now()).toUtc())) return null;

    final unowned = getUnownedGachaAnimals(seriesId: seriesId);
    if (unowned.isEmpty) return null;

    final coins = getCoins();
    if (coins < series.pullCost) return null;

    final random = rng ?? Random();
    final currentPity = getGachaPity(seriesId: seriesId);
    final pullNumber = currentPity + 1;
    final newChance = series.getNewAnimalChanceForPull(pullNumber);

    // Spend pull cost up front & increment this series' monotonic pull counter
    int remainingCoins = coins - series.pullCost;
    _setInt("coins", remainingCoins);
    _setInt(_pullsKey(seriesId), getGachaTotalPulls(seriesId: seriesId) + 1);

    final bool hitHardPity = pullNumber >= series.hardPity;
    final bool hitSoftPity =
        pullNumber >= series.softPityStart && pullNumber < series.hardPity;

    if (hitHardPity || random.nextDouble() < newChance) {
      int totalWeight = 0;
      for (final g in unowned) {
        totalWeight += g.rarity.weight;
      }
      int roll = random.nextInt(totalWeight);
      GachaAnimalInfo picked = unowned.last;
      for (final g in unowned) {
        roll -= g.rarity.weight;
        if (roll < 0) {
          picked = g;
          break;
        }
      }

      _setInt(picked.id, 1);
      _setInt(_pityKey(seriesId), 0);
      syncWithCloud(coinsSpent: true, preferLocalProfile: true);

      return GachaPullResult(
        seriesId: seriesId,
        outcome: GachaPullOutcome.newAnimal,
        animal: picked,
        coinsSpent: series.pullCost,
        coinsRefunded: 0,
        triggeredHardPity: hitHardPity,
        triggeredSoftPity: hitSoftPity,
        pityAfter: 0,
        hardPityLimit: series.hardPity,
      );
    }

    // Non-new pull -> this series' pity increments by 1 AND player gets a coin rebate!
    final int nextPity = min(series.hardPity - 1, pullNumber);
    _setInt(_pityKey(seriesId), nextPity);

    final ownedInSeries = getUnlockedGachaAnimals(seriesId: seriesId);
    if (ownedInSeries.isNotEmpty && random.nextDouble() < 0.30) {
      final dupe = ownedInSeries[random.nextInt(ownedInSeries.length)];
      final refund = dupe.duplicateRefund;
      _setInt("coins", remainingCoins + refund);
      syncWithCloud(coinsSpent: true, preferLocalProfile: true);

      return GachaPullResult(
        seriesId: seriesId,
        outcome: GachaPullOutcome.duplicateAnimal,
        animal: dupe,
        coinsSpent: series.pullCost,
        coinsRefunded: refund,
        triggeredHardPity: false,
        triggeredSoftPity: false,
        pityAfter: nextPity,
        hardPityLimit: series.hardPity,
      );
    }

    // Lucky Coin Pouch rebate
    final pouchRoll = random.nextDouble();
    final String pouchLabel;
    final int refund;
    if (pouchRoll < 0.65) {
      pouchLabel = "Lucky Coin Pouch";
      refund = 10;
    } else if (pouchRoll < 0.90) {
      pouchLabel = "Silver Coin Pouch";
      refund = 15;
    } else {
      pouchLabel = "Golden Jackpot Pouch";
      refund = 20;
    }
    _setInt("coins", remainingCoins + refund);
    syncWithCloud(coinsSpent: true, preferLocalProfile: true);

    return GachaPullResult(
      seriesId: seriesId,
      outcome: GachaPullOutcome.coinPouch,
      pouchLabel: pouchLabel,
      coinsSpent: series.pullCost,
      coinsRefunded: refund,
      triggeredHardPity: false,
      triggeredSoftPity: false,
      pityAfter: nextPity,
      hardPityLimit: series.hardPity,
    );
  }

  Map<String, Map<String, int>> buildGachaSeriesStatePayload() {
    final map = <String, Map<String, int>>{};
    for (final s in gachaSeriesCatalog) {
      final p = getGachaPity(seriesId: s.id);
      final t = getGachaTotalPulls(seriesId: s.id);
      if (p > 0 || t > 0) {
        map[s.id] = {"pity": p, "totalPulls": t};
      }
    }
    return map;
  }

  /// Helper for unit/widget tests to reset cosmetic & gacha state cleanly.
  void resetCosmeticsForTest({int coins = 0}) {
    _setInt("coins", coins);
    for (final s in gachaSeriesCatalog) {
      _setInt(_pityKey(s.id), 0);
      _setInt(_pullsKey(s.id), 0);
    }
    _setString("selected_background", "classic_snow");
    for (final bg in boardBackgrounds) {
      if (bg.cost > 0) _setInt("bg_unlocked_${bg.id}", 0);
    }
    for (final g in gachaAnimals) {
      _setInt(g.id, 0);
    }
    playerAnimals = "Seal Penguin";
    lastSavedAnimals = "Seal Penguin";
    _setString("animals", playerAnimals);
  }

  List<String> getSelectedAnimals() {
    var list = playerAnimals.trim().split(RegExp(r'\s+'));
    if (list.length < 2) {
      if (list.isEmpty || list[0].isEmpty) {
        list = ["Seal", "Penguin"];
      } else {
        list = [list[0], list[0] == "Seal" ? "Penguin" : "Seal"];
      }
      playerAnimals = "${list[0]} ${list[1]}";
    }
    return list.take(2).toList();
  }

  void switchAvatars() {
    var selected = getSelectedAnimals();
    playerAnimals = "${selected[1]} ${selected[0]}";
  }

  void resetSelection() {
    playerAnimals = lastSavedAnimals;
  }

  Future<void> saveAvatars() async {
    _fallbackStorage["animals"] = playerAnimals;
    if (_prefs != null) {
      try {
        await _prefs!.setString("animals", playerAnimals);
      } catch (_) {}
    }
    lastSavedAnimals = playerAnimals;
    syncWithCloud(preferLocalProfile: true);
  }

  void changeAvatar(int playerIndex, String animal) {
    var selected = getSelectedAnimals();
    if (playerIndex == 0) {
      playerAnimals = "$animal ${selected[1]}";
    } else {
      playerAnimals = "${selected[0]} $animal";
    }
  }

  // ============================================================================
  // STATS & WIN STREAKS (OFFLINE + ONLINE)
  // ============================================================================
  int getGames() => _getInt("games", 0);
  int getWins() => _getInt("wins", 0);
  int getLosses() => _getInt("losses", 0);

  int getOnlineGames() => _getInt("online_games", 0);
  int getOnlineWins() => _getInt("online_wins", 0);
  int getOnlineLosses() => _getInt("online_losses", 0);
  int getAiHardWins() => _getInt("ai_hard_wins", 0);
  int getCurrentStreak() => _getInt("current_streak", 0);
  int getBestStreak() => _getInt("best_streak", 0);

  bool hasRecordedAsyncResult(String code) {
    final clean = code.trim().toUpperCase();
    if (clean.isEmpty) return false;
    final raw = _getString("recorded_async_codes") ?? "";
    if (raw.isEmpty) return false;
    return raw.split(",").contains(clean);
  }

  void markAsyncResultRecorded(String code) {
    final clean = code.trim().toUpperCase();
    if (clean.isEmpty) return;
    final raw = _getString("recorded_async_codes") ?? "";
    final list = raw.isEmpty
        ? <String>[]
        : raw.split(",").where((s) => s.isNotEmpty).toList();
    if (!list.contains(clean)) {
      list.add(clean);
      if (list.length > 100) {
        list.removeRange(0, list.length - 100);
      }
      _setString("recorded_async_codes", list.join(","));
    }
  }

  void incrementGames() {
    _setInt("games", getGames() + 1);
  }

  void incrementWins() {
    _setInt("wins", getWins() + 1);
  }

  void incrementLosses() {
    _setInt("losses", getLosses() + 1);
  }

  void recordMatchResult({
    required bool won,
    required bool isOnline,
    AiDifficulty? aiDifficulty,
  }) {
    if (isOnline) {
      _setInt("online_games", getOnlineGames() + 1);
      if (won) {
        _setInt("online_wins", getOnlineWins() + 1);
      } else {
        _setInt("online_losses", getOnlineLosses() + 1);
      }
      recordQuestProgress("hard_or_online");
    } else if (aiDifficulty != null) {
      _setInt("games", getGames() + 1);
      if (won) {
        _setInt("wins", getWins() + 1);
        if (aiDifficulty == AiDifficulty.hard) {
          _setInt("ai_hard_wins", getAiHardWins() + 1);
          recordQuestProgress("hard_or_online");
        }
      } else {
        _setInt("losses", getLosses() + 1);
      }
    }

    if (won) {
      final streak = getCurrentStreak() + 1;
      _setInt("current_streak", streak);
      if (streak > getBestStreak()) {
        _setInt("best_streak", streak);
      }
    } else {
      _setInt("current_streak", 0);
    }

    recordQuestProgress("play_matches");
    syncWithCloud(matchFinished: true);
    submitLeaderboardEntry();
  }

  // ============================================================================
  // DAILY QUESTS
  // ============================================================================
  String _todayKey() {
    final now = DateTime.now();
    return "${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}";
  }

  void _ensureDailyQuestDate() {
    final today = _todayKey();
    final saved = _getString("quest_date");
    if (saved != today) {
      _setString("quest_date", today);
      for (final q in dailyQuests) {
        _setInt("quest_prog_${q.id}", 0);
        _setBool("quest_claimed_${q.id}", false);
      }
    }
  }

  int getQuestProgress(String questId) {
    _ensureDailyQuestDate();
    return _getInt("quest_prog_$questId", 0);
  }

  bool isQuestClaimed(String questId) {
    _ensureDailyQuestDate();
    return _getBool("quest_claimed_$questId", false);
  }

  void recordQuestProgress(String questId, {int amount = 1}) {
    _ensureDailyQuestDate();
    final quest = dailyQuests.where((q) => q.id == questId).firstOrNull;
    if (quest == null) return;
    final curr = getQuestProgress(questId);
    final next = min(quest.target, curr + amount);
    _setInt("quest_prog_$questId", next);
  }

  bool canClaimQuest(String questId) {
    _ensureDailyQuestDate();
    final quest = dailyQuests.where((q) => q.id == questId).firstOrNull;
    if (quest == null) return false;
    return !isQuestClaimed(questId) && getQuestProgress(questId) >= quest.target;
  }

  int claimQuest(String questId) {
    if (!canClaimQuest(questId)) return 0;
    final quest = dailyQuests.firstWhere((q) => q.id == questId);
    _setBool("quest_claimed_$questId", true);
    addCoins(quest.rewardCoins);
    return quest.rewardCoins;
  }

  int getUnclaimedQuestCount() {
    _ensureDailyQuestDate();
    int count = 0;
    for (final q in dailyQuests) {
      if (canClaimQuest(q.id)) count++;
    }
    return count;
  }

  String _getApiUrl(String path) {
    if (path.startsWith("http://") || path.startsWith("https://")) return path;
    return "${getApiBaseUrl()}$path";
  }

  // ============================================================================
  // ANONYMOUS SYNC KEY (NO ACCOUNT / NO EMAIL CROSS-DEVICE SYNC)
  // ============================================================================
  static const String _syncAlphabet = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";

  static String normalizeSyncToken(String raw) {
    var clean = raw.toUpperCase().replaceAll(RegExp(r'[\s-]+'), '');
    if (clean.startsWith("YUT")) {
      clean = clean.substring(3);
    }
    if (clean.length != 16) return "";
    for (int i = 0; i < clean.length; i++) {
      if (!_syncAlphabet.contains(clean[i])) return "";
    }
    return "YUT-${clean.substring(0, 4)}-${clean.substring(4, 8)}-${clean.substring(8, 12)}-${clean.substring(12, 16)}";
  }

  String? getSyncToken() {
    final raw = _getString("sync_token");
    if (raw == null || raw.isEmpty) return null;
    final norm = normalizeSyncToken(raw);
    return norm.isEmpty ? null : norm;
  }

  bool isSyncEnabled() => getSyncToken() != null;

  void _saveSyncToken(String token) {
    _setString("sync_token", token);
  }

  void disconnectSyncLocal() {
    _fallbackStorage.remove("sync_token");
    if (_prefs != null) {
      try {
        _prefs!.remove("sync_token");
      } catch (_) {}
    }
  }

  Map<String, dynamic> _buildSyncProfilePayload({
    String? token,
    bool coinsSpent = false,
    bool preferLocalProfile = false,
    bool matchFinished = false,
  }) {
    return {
      if (token != null) "token": token,
      "playerId": getPlayerId(),
      "displayName": hasCustomFirstName() ? getDisplayName() : "",
      "coins": getCoins(),
      "coinsSpent": coinsSpent,
      "preferLocalProfile": preferLocalProfile,
      "matchFinished": matchFinished,
      "unlockedAnimals": getUnlockedAvatars().join(" "),
      "selectedAnimals": getSelectedAnimals().join(" "),
      "unlockedBackgrounds": getUnlockedBackgroundIds().join(" "),
      "selectedBackground": getSelectedBackgroundId(),
      "gachaPity": getGachaPity(seriesId: defaultGachaSeriesId),
      "gachaTotalPulls": getGachaTotalPulls(seriesId: defaultGachaSeriesId),
      "gachaSeriesState": buildGachaSeriesStatePayload(),
      "games": getGames(),
      "wins": getWins(),
      "losses": getLosses(),
      "onlineGames": getOnlineGames(),
      "onlineWins": getOnlineWins(),
      "onlineLosses": getOnlineLosses(),
      "aiHardWins": getAiHardWins(),
      "currentStreak": getCurrentStreak(),
      "bestStreak": getBestStreak(),
    };
  }

  void _applySyncProfile(Map<String, dynamic> profile) {
    final remotePlayerId = (profile["playerId"] ?? "").toString().trim();
    if (remotePlayerId.isNotEmpty && !remotePlayerId.contains("@")) {
      _setString("guest_player_id", remotePlayerId);
    }

    final remoteName =
        sanitizeFirstName((profile["displayName"] ?? "").toString());
    if (remoteName.isNotEmpty) {
      _setString("guest_display_name", remoteName);
    }

    if (profile["coins"] is num) _setInt("coins", (profile["coins"] as num).toInt());
    if (profile["games"] is num) _setInt("games", (profile["games"] as num).toInt());
    if (profile["wins"] is num) _setInt("wins", (profile["wins"] as num).toInt());
    if (profile["losses"] is num) _setInt("losses", (profile["losses"] as num).toInt());
    if (profile["onlineGames"] is num) {
      _setInt("online_games", (profile["onlineGames"] as num).toInt());
    }
    if (profile["onlineWins"] is num) {
      _setInt("online_wins", (profile["onlineWins"] as num).toInt());
    }
    if (profile["onlineLosses"] is num) {
      _setInt("online_losses", (profile["onlineLosses"] as num).toInt());
    }
    if (profile["aiHardWins"] is num) {
      _setInt("ai_hard_wins", (profile["aiHardWins"] as num).toInt());
    }
    if (profile["currentStreak"] is num) {
      _setInt("current_streak", (profile["currentStreak"] as num).toInt());
    }
    if (profile["bestStreak"] is num) {
      _setInt("best_streak", (profile["bestStreak"] as num).toInt());
    }
    if (profile["gachaPity"] is num) {
      _setInt(
        _pityKey(defaultGachaSeriesId),
        (profile["gachaPity"] as num).toInt().clamp(0, gachaHardPity - 1),
      );
    }
    if (profile["gachaTotalPulls"] is num) {
      _setInt(
        _pullsKey(defaultGachaSeriesId),
        max(0, (profile["gachaTotalPulls"] as num).toInt()),
      );
    }
    if (profile["gachaSeriesState"] is Map) {
      final rawMap = profile["gachaSeriesState"] as Map;
      for (final s in gachaSeriesCatalog) {
        final entry = rawMap[s.id];
        if (entry is Map) {
          if (entry["pity"] is num) {
            _setInt(
              _pityKey(s.id),
              (entry["pity"] as num).toInt().clamp(0, s.hardPity - 1),
            );
          }
          if (entry["totalPulls"] is num) {
            _setInt(
              _pullsKey(s.id),
              max(0, (entry["totalPulls"] as num).toInt()),
            );
          }
        }
      }
    }

    final unlockedStr = (profile["unlockedAnimals"] ?? "Seal Penguin").toString();
    for (final animal in unlockedStr.split(RegExp(r'\s+'))) {
      if (assetPrefixes.containsKey(animal)) {
        _setInt(animal, 1);
      }
    }

    final selectedStr = (profile["selectedAnimals"] ?? "").toString().trim();
    if (selectedStr.isNotEmpty) {
      final parts = selectedStr
          .split(RegExp(r'\s+'))
          .where((a) => assetPrefixes.containsKey(a) && isUnlocked(a))
          .toList();
      if (parts.length >= 2) {
        playerAnimals = "${parts[0]} ${parts[1]}";
        lastSavedAnimals = playerAnimals;
        _setString("animals", playerAnimals);
      }
    }

    final unlockedBgStr =
        (profile["unlockedBackgrounds"] ?? "classic_snow").toString();
    for (final bgId in unlockedBgStr.split(RegExp(r'\s+'))) {
      if (boardBackgrounds.any((b) => b.id == bgId)) {
        _setInt("bg_unlocked_$bgId", 1);
      }
    }

    final selectedBg = (profile["selectedBackground"] ?? "").toString().trim();
    if (selectedBg.isNotEmpty && isBackgroundUnlocked(selectedBg)) {
      _setString("selected_background", selectedBg);
    }
  }

  Future<String> createSyncKey() async {
    final res = await http
        .post(
          Uri.parse(_getApiUrl("/api/sync?action=create")),
          headers: {"Content-Type": "application/json"},
          body: jsonEncode(_buildSyncProfilePayload()),
        )
        .timeout(const Duration(seconds: 6));

    final data = jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode == 200 &&
        data["success"] == true &&
        data["token"] != null) {
      final token = normalizeSyncToken(data["token"].toString());
      if (token.isEmpty) throw Exception("Invalid sync key returned");
      _saveSyncToken(token);
      if (data["profile"] is Map<String, dynamic>) {
        _applySyncProfile(data["profile"] as Map<String, dynamic>);
      }
      return token;
    }
    throw Exception(data["error"] ?? "Could not generate sync key");
  }

  Future<String> linkSyncKey(String rawToken) async {
    final normalized = normalizeSyncToken(rawToken);
    if (normalized.isEmpty) {
      throw Exception("Invalid key format. Example: YUT-4K9M-7P2X-8R5Q-3N6W");
    }

    final res = await http
        .post(
          Uri.parse(_getApiUrl("/api/sync?action=link")),
          headers: {"Content-Type": "application/json"},
          body: jsonEncode(_buildSyncProfilePayload(token: normalized)),
        )
        .timeout(const Duration(seconds: 6));

    final data = jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode == 200 && data["success"] == true) {
      _saveSyncToken(normalized);
      if (data["profile"] is Map<String, dynamic>) {
        _applySyncProfile(data["profile"] as Map<String, dynamic>);
      }
      submitLeaderboardEntry();
      return normalized;
    }
    throw Exception(data["error"] ?? "Could not link sync key");
  }

  Future<bool> syncWithCloud({
    bool coinsSpent = false,
    bool preferLocalProfile = false,
    bool matchFinished = false,
  }) async {
    final token = getSyncToken();
    if (token == null) return false;

    try {
      final res = await http
          .post(
            Uri.parse(_getApiUrl("/api/sync?action=sync")),
            headers: {"Content-Type": "application/json"},
            body: jsonEncode(
              _buildSyncProfilePayload(
                token: token,
                coinsSpent: coinsSpent,
                preferLocalProfile: preferLocalProfile,
                matchFinished: matchFinished,
              ),
            ),
          )
          .timeout(const Duration(seconds: 5));

      if (res.statusCode == 200) {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        if (data["success"] == true &&
            data["profile"] is Map<String, dynamic>) {
          _applySyncProfile(data["profile"] as Map<String, dynamic>);
          return true;
        }
      } else if (res.statusCode == 404) {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        if (data["code"] == "not_found") {
          disconnectSyncLocal();
        }
      }
    } catch (_) {}
    return false;
  }

  Future<bool> deleteCloudSyncCopy() async {
    final token = getSyncToken();
    disconnectSyncLocal();
    if (token == null) return true;

    try {
      final res = await http
          .post(
            Uri.parse(_getApiUrl("/api/sync?action=delete")),
            headers: {"Content-Type": "application/json"},
            body: jsonEncode({"token": token}),
          )
          .timeout(const Duration(seconds: 5));
      return res.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  // ============================================================================
  // ONLINE HUB API HELPERS (LOBBY STATUS, LEADERBOARD, ASYNC MATCHES)
  // ============================================================================
  Future<Map<String, int>> fetchLobbyStatus() async {
    try {
      final ts = DateTime.now().millisecondsSinceEpoch;
      final res = await http
          .get(Uri.parse(_getApiUrl("/api/ws/lobby?action=status&t=$ts")))
          .timeout(const Duration(seconds: 4));
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        return {
          "waitingCount": (data["waitingCount"] as num?)?.toInt() ?? 0,
          "activeMatches": (data["activeMatches"] as num?)?.toInt() ?? 0,
          "onlineCount": (data["onlineCount"] as num?)?.toInt() ?? 0,
        };
      }
    } catch (_) {}
    return {"waitingCount": 0, "activeMatches": 0, "onlineCount": 0};
  }

  Future<Map<String, dynamic>> fetchLeaderboard() async {
    final pid = Uri.encodeComponent(getPlayerId());
    final ts = DateTime.now().millisecondsSinceEpoch;
    final res = await http
        .get(Uri.parse(_getApiUrl("/api/leaderboard?playerId=$pid&t=$ts")))
        .timeout(const Duration(seconds: 5));
    if (res.statusCode == 200) {
      return jsonDecode(res.body) as Map<String, dynamic>;
    }
    throw Exception("Failed to load leaderboard");
  }

  Future<void> submitLeaderboardEntry() async {
    try {
      final avatar = getSelectedAnimals().first;
      await http
          .post(
            Uri.parse(_getApiUrl("/api/leaderboard")),
            headers: {"Content-Type": "application/json"},
            body: jsonEncode({
              "playerId": getPlayerId(),
              "name": getDisplayName(),
              "avatar": avatar,
              "onlineWins": getOnlineWins(),
              "onlineLosses": getOnlineLosses(),
              "aiWins": getWins(),
              "aiHardWins": getAiHardWins(),
              "bestStreak": getBestStreak(),
            }),
          )
          .timeout(const Duration(seconds: 4));
    } catch (_) {}
  }

  Future<List<Map<String, dynamic>>> listAsyncGames() async {
    final pid = Uri.encodeComponent(getPlayerId());
    final res = await http
        .get(Uri.parse(_getApiUrl("/api/async_games?action=list&playerId=$pid")))
        .timeout(const Duration(seconds: 5));
    if (res.statusCode == 200) {
      final data = jsonDecode(res.body) as Map<String, dynamic>;
      final list = (data["games"] as List?) ?? [];
      return list.cast<Map<String, dynamic>>();
    }
    throw Exception("Could not load turn-based matches");
  }

  Future<Map<String, dynamic>> createAsyncGame({int targetScore = 4}) async {
    final res = await http
        .post(
          Uri.parse(_getApiUrl("/api/async_games?action=create")),
          headers: {"Content-Type": "application/json"},
          body: jsonEncode({
            "playerId": getPlayerId(),
            "name": getDisplayName(),
            "avatar": getSelectedAnimals().first,
            "targetScore": targetScore,
          }),
        )
        .timeout(const Duration(seconds: 5));
    final data = jsonDecode(res.body);
    if (res.statusCode == 200 && data["game"] != null) {
      return data["game"] as Map<String, dynamic>;
    }
    throw Exception(data["error"] ?? "Failed to create async match");
  }

  Future<Map<String, dynamic>> joinAsyncGame(String code) async {
    final res = await http
        .post(
          Uri.parse(_getApiUrl("/api/async_games?action=join")),
          headers: {"Content-Type": "application/json"},
          body: jsonEncode({
            "code": code.trim().toUpperCase(),
            "playerId": getPlayerId(),
            "name": getDisplayName(),
            "avatar": getSelectedAnimals().first,
          }),
        )
        .timeout(const Duration(seconds: 5));
    final data = jsonDecode(res.body);
    if (res.statusCode == 200 && data["game"] != null) {
      return data["game"] as Map<String, dynamic>;
    }
    throw Exception(data["error"] ?? "Failed to join async match");
  }

  Future<Map<String, dynamic>> getAsyncGame(String code) async {
    final clean = Uri.encodeComponent(code.trim().toUpperCase());
    final res = await http
        .get(Uri.parse(_getApiUrl("/api/async_games?action=get&code=$clean")))
        .timeout(const Duration(seconds: 5));
    final data = jsonDecode(res.body);
    if (res.statusCode == 200 && data["game"] != null) {
      return data["game"] as Map<String, dynamic>;
    }
    throw Exception(data["error"] ?? "Match not found");
  }

  Future<Map<String, dynamic>> submitAsyncTurn({
    required String code,
    required int version,
    required Map<String, dynamic> state,
    required String summary,
  }) async {
    final res = await http
        .post(
          Uri.parse(_getApiUrl("/api/async_games?action=submit_turn")),
          headers: {"Content-Type": "application/json"},
          body: jsonEncode({
            "code": code.trim().toUpperCase(),
            "playerId": getPlayerId(),
            "version": version,
            "state": state,
            "summary": summary,
          }),
        )
        .timeout(const Duration(seconds: 6));
    final data = jsonDecode(res.body);
    if (res.statusCode == 200 && data["game"] != null) {
      return data["game"] as Map<String, dynamic>;
    }
    throw Exception(data["error"] ?? "Failed to submit turn");
  }

  Future<void> forfeitAsyncGame(String code) async {
    await http
        .post(
          Uri.parse(_getApiUrl("/api/async_games?action=forfeit")),
          headers: {"Content-Type": "application/json"},
          body: jsonEncode({
            "code": code.trim().toUpperCase(),
            "playerId": getPlayerId(),
          }),
        )
        .timeout(const Duration(seconds: 5));
  }
}
