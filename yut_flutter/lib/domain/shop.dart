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

class Shop {
  static final Shop instance = Shop._internal();

  Shop._internal();

  SharedPreferences? _prefs;
  bool _initialized = false;
  final Map<String, dynamic> _fallbackStorage = {};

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

  bool isUnlocked(String animal) {
    if ((costs[animal] ?? -1) == 0) return true;
    return _getInt(animal, 0) != 0;
  }

  bool makePurchase(String animal) {
    int cost = costs[animal] ?? 0;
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
      costs.keys.where((animal) => isUnlocked(animal)).toList();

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

    final unlockedStr = (profile["unlockedAnimals"] ?? "Seal Penguin").toString();
    for (final animal in unlockedStr.split(RegExp(r'\s+'))) {
      if (costs.containsKey(animal)) {
        _setInt(animal, 1);
      }
    }

    final selectedStr = (profile["selectedAnimals"] ?? "").toString().trim();
    if (selectedStr.isNotEmpty) {
      final parts = selectedStr
          .split(RegExp(r'\s+'))
          .where((a) => costs.containsKey(a) && isUnlocked(a))
          .toList();
      if (parts.length >= 2) {
        playerAnimals = "${parts[0]} ${parts[1]}";
        lastSavedAnimals = playerAnimals;
        _setString("animals", playerAnimals);
      }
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
