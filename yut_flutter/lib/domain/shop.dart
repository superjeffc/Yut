import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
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
    "Rabbit": 10,
    "Bird": 10,
    "Hedgehog": 10,
    "Fennec-Fox": 10,
    "Polar-Bear": 50,
    "Leopard": 60,
    "Husky": 100,
  };

  final Map<String, String> assetPrefixes = {
    "Seal": "seal",
    "Penguin": "penguin",
    "Rabbit": "rabbit",
    "Bird": "bird",
    "Hedgehog": "hedgehog",
    "Fennec-Fox": "fennecfox",
    "Polar-Bear": "polarbear",
    "Leopard": "leopard",
    "Husky": "husky",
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
  // PLAYER IDENTITY & PREFERENCES
  // ============================================================================
  String getPlayerId() {
    final linked = getLinkedEmail();
    if (linked != null && linked.isNotEmpty) return linked;
    String? guestId = _getString("guest_player_id");
    if (guestId == null || guestId.isEmpty) {
      guestId = "guest_${DateTime.now().millisecondsSinceEpoch}_${Random().nextInt(99999)}";
      _setString("guest_player_id", guestId);
    }
    return guestId;
  }

  String getDisplayName() {
    final linked = getLinkedName();
    if (linked != null && linked.isNotEmpty) return linked;
    final custom = _getString("guest_display_name");
    if (custom != null && custom.trim().isNotEmpty) return custom.trim();
    final pid = getPlayerId();
    final suffix = pid.length >= 4 ? pid.substring(pid.length - 4) : "1000";
    return "Player $suffix";
  }

  void setGuestDisplayName(String name) {
    final clean = name.trim();
    if (clean.isNotEmpty) {
      _setString("guest_display_name", clean.length > 20 ? clean.substring(0, 20) : clean);
    }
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

  void addCoins(int amount, {bool sync = false}) {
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
    syncWithCloud();
  }

  void incrementWins() {
    _setInt("wins", getWins() + 1);
    syncWithCloud();
  }

  void incrementLosses() {
    _setInt("losses", getLosses() + 1);
    syncWithCloud();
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
    syncWithCloud();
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
    addCoins(quest.rewardCoins, sync: true);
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

  // ============================================================================
  // ACCOUNT LINKING & CLOUD SYNC
  // ============================================================================
  String? getLinkedEmail() => _getString("linked_email");

  String? getLinkedName() {
    final rawName = _getString("linked_name");
    if (rawName == null || rawName.isEmpty) return null;
    return rawName.trim().split(RegExp(r'\s+')).first;
  }

  String? getLinkedToken() => _getString("linked_token");

  void linkAccount(String email, String name, String token) {
    _setString("linked_email", email);
    _setString("linked_name", name);
    _setString("linked_token", token);
  }

  void unlinkAccount() {
    _fallbackStorage.remove("linked_email");
    _fallbackStorage.remove("linked_name");
    _fallbackStorage.remove("linked_token");
    if (_prefs != null) {
      try {
        _prefs!.remove("linked_email");
        _prefs!.remove("linked_name");
        _prefs!.remove("linked_token");
      } catch (_) {}
    }
  }

  String _getApiUrl(String path) {
    if (path.startsWith("http://") || path.startsWith("https://")) return path;
    return "${getApiBaseUrl()}$path";
  }

  Future<bool> deleteAccountAndCloudData() async {
    String? email = getLinkedEmail();
    unlinkAccount();

    if (email != null && email.isNotEmpty) {
      try {
        await http
            .post(
              Uri.parse(_getApiUrl("/api/auth?action=delete_account")),
              headers: {"Content-Type": "application/json"},
              body: jsonEncode({"email": email}),
            )
            .timeout(const Duration(seconds: 5));
        return true;
      } catch (_) {}
    }
    return true;
  }

  Future<bool> syncWithCloud({bool coinsSpent = false}) async {
    String? token = getLinkedToken();
    if (token == null) return false;

    try {
      final response = await http
          .post(
            Uri.parse(_getApiUrl("/api/auth?action=google")),
            headers: {"Content-Type": "application/json"},
            body: jsonEncode({
              "token": token,
              "coins": getCoins(),
              "coinsSpent": coinsSpent,
              "unlockedAnimals": getUnlockedAvatars().join(" "),
              "games": getGames(),
              "wins": getWins(),
              "losses": getLosses(),
              "onlineGames": getOnlineGames(),
              "onlineWins": getOnlineWins(),
              "onlineLosses": getOnlineLosses(),
            }),
          )
          .timeout(const Duration(seconds: 5));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data["success"] == true) {
          _applyCloudPayload(data);
          return true;
        }
      }
    } catch (_) {}
    return false;
  }

  Future<bool> loginAndSyncGoogle(String token, String email, String name) async {
    final response = await http
        .post(
          Uri.parse(_getApiUrl("/api/auth?action=google")),
          headers: {"Content-Type": "application/json"},
          body: jsonEncode({
            "token": token,
            "coins": getCoins(),
            "unlockedAnimals": getUnlockedAvatars().join(" "),
            "games": getGames(),
            "wins": getWins(),
            "losses": getLosses(),
            "onlineGames": getOnlineGames(),
            "onlineWins": getOnlineWins(),
            "onlineLosses": getOnlineLosses(),
          }),
        )
        .timeout(const Duration(seconds: 5));

    final data = jsonDecode(response.body);
    if (response.statusCode == 200 && data["success"] == true) {
      linkAccount(email, name, token);
      _applyCloudPayload(data);
      submitLeaderboardEntry();
      return true;
    } else {
      throw Exception(data["error"] ?? "Authentication failed");
    }
  }

  void _applyCloudPayload(Map<String, dynamic> data) {
    _setInt("coins", data["coins"] ?? getCoins());
    _setInt("games", data["games"] ?? getGames());
    _setInt("wins", data["wins"] ?? getWins());
    _setInt("losses", data["losses"] ?? getLosses());
    if (data["onlineGames"] != null) _setInt("online_games", data["onlineGames"]);
    if (data["onlineWins"] != null) _setInt("online_wins", data["onlineWins"]);
    if (data["onlineLosses"] != null) _setInt("online_losses", data["onlineLosses"]);

    String remoteAnimalsStr = data["unlockedAnimals"] ?? "Seal Penguin";
    var remoteAnimalsList =
        remoteAnimalsStr.split(" ").where((s) => s.isNotEmpty).toList();
    for (var animal in remoteAnimalsList) {
      if (costs.containsKey(animal)) {
        _setInt(animal, 1);
      }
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
    final res = await http
        .get(Uri.parse(_getApiUrl("/api/leaderboard?playerId=$pid")))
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
