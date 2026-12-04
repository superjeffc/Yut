import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:web_socket_channel/web_socket_channel.dart';
import '../utils/web_interop.dart';
import 'game_controller.dart';
import 'shop.dart';
import 'sound_service.dart';

class PendingMatch {
  final String roomId;
  final int playerIndex;
  final String opponentName;
  final String opponentAvatar;
  final DateTime foundAt;

  const PendingMatch({
    required this.roomId,
    required this.playerIndex,
    required this.opponentName,
    required this.opponentAvatar,
    required this.foundAt,
  });
}

class MatchmakingService extends ChangeNotifier {
  WebSocketChannel? _lobbyChannel;
  Timer? _waitTimer;
  Timer? _presenceTimer;
  Timer? _bannerTimer;
  Timer? _pingTimer;
  Timer? _postCancelRefreshTimer;
  bool _disposed = false;

  bool isSearching = false;
  bool isBackgroundMode = false;
  int waitSeconds = 0;
  String statusMessage = "Ready";
  String? errorMessage;
  String? outdatedMinVersion;

  int waitingCount = 0;
  int activeMatches = 0;
  int onlineCount = 0;

  PendingMatch? pendingMatch;
  int pendingSecondsLeft = 0;

  void Function(PendingMatch match)? onImmediateMatch;

  MatchmakingService() {
    refreshLobbyStatus();
    _presenceTimer = Timer.periodic(const Duration(seconds: 20), (_) {
      if (!isSearching) {
        refreshLobbyStatus();
      }
    });
  }

  Future<void> refreshLobbyStatus() async {
    final status = await Shop.instance.fetchLobbyStatus();
    if (_disposed) return;
    waitingCount = status["waitingCount"] ?? 0;
    activeMatches = status["activeMatches"] ?? 0;
    onlineCount = status["onlineCount"] ?? 0;
    notifyListeners();
  }

  static String generatePrivateRoomCode() {
    const chars = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";
    final rand = Random();
    return List.generate(6, (_) => chars[rand.nextInt(chars.length)]).join();
  }

  void startSearch({
    bool background = false,
    void Function(PendingMatch match)? onMatch,
  }) {
    cancelSearch(silent: true);

    isSearching = true;
    isBackgroundMode = background;
    waitSeconds = 0;
    errorMessage = null;
    outdatedMinVersion = null;
    statusMessage = "Connecting to matchmaking lobby...";
    onImmediateMatch = onMatch;
    notifyListeners();

    final shop = Shop.instance;
    final playerId = Uri.encodeComponent(shop.getPlayerId());
    final email = Uri.encodeComponent(
      shop.getLinkedEmail() ?? "guest_${shop.getPlayerId()}",
    );
    final name = Uri.encodeComponent(shop.getDisplayName());
    final avatar = Uri.encodeComponent(shop.getSelectedAnimals().first);

    final wsUrl = getWsUrl(
      "/api/ws/lobby?playerId=$playerId&email=$email&name=$name&avatar=$avatar&clientVersion=${GameController.appVersion}",
    );

    try {
      _lobbyChannel = WebSocketChannel.connect(Uri.parse(wsUrl));

      _waitTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!isSearching) return;
        waitSeconds++;
        notifyListeners();
      });

      _pingTimer = Timer.periodic(const Duration(seconds: 9), (_) {
        try {
          _lobbyChannel?.sink.add(jsonEncode({"type": "ping"}));
        } catch (_) {}
      });

      _lobbyChannel!.stream.listen(
        (event) {
          final data = jsonDecode(event.toString()) as Map<String, dynamic>;
          final type = data["type"];

          if (type == "outdated_client") {
            outdatedMinVersion =
                (data["minVersion"] ?? GameController.appVersion).toString();
            errorMessage = data["message"]?.toString() ??
                "Please update the app to play online.";
            _stopSocketOnly();
            isSearching = false;
            notifyListeners();
            return;
          }

          if (type == "ping") {
            try {
              _lobbyChannel?.sink.add(jsonEncode({"type": "pong"}));
            } catch (_) {}
            _updateCountsFromData(data);
            return;
          }

          if (type == "pong" || type == "lobby_status") {
            _updateCountsFromData(data);
            return;
          }

          if (type == "waiting") {
            statusMessage = "Searching for an opponent...";
            _updateCountsFromData(data);
            notifyListeners();
            return;
          }

          if (type == "matched") {
            final opp = (data["opponent"] as Map<String, dynamic>?) ?? {};
            final match = PendingMatch(
              roomId: (data["room"] ?? "").toString(),
              playerIndex: (data["playerIndex"] as num?)?.toInt() ?? 0,
              opponentName: (opp["name"] ?? "Opponent").toString(),
              opponentAvatar: (opp["avatar"] ?? "Penguin").toString(),
              foundAt: DateTime.now(),
            );

            _stopSocketOnly();
            isSearching = false;
            SoundService.instance.play("match", haptic: true, heavyHaptic: true);

            if (!isBackgroundMode && onImmediateMatch != null) {
              final cb = onImmediateMatch!;
              onImmediateMatch = null;
              notifyListeners();
              cb(match);
            } else {
              // Background matchmaking: surface global Accept/Decline banner!
              pendingMatch = match;
              pendingSecondsLeft = 12;
              _bannerTimer?.cancel();
              _bannerTimer = Timer.periodic(const Duration(seconds: 1), (t) {
                pendingSecondsLeft--;
                if (pendingSecondsLeft <= 0) {
                  t.cancel();
                  pendingMatch = null;
                }
                notifyListeners();
              });
              notifyListeners();
            }
          }
        },
        onDone: () {
          if (isSearching) {
            errorMessage = "Connection to lobby lost. Tap retry to search again.";
            statusMessage = "Disconnected";
            isSearching = false;
            _stopTimersOnly();
            notifyListeners();
          }
        },
        onError: (_) {
          if (isSearching) {
            errorMessage = "Could not connect to online lobby.";
            statusMessage = "Connection failed";
            isSearching = false;
            _stopTimersOnly();
            notifyListeners();
          }
        },
      );
    } catch (e) {
      errorMessage = "Connection error: $e";
      statusMessage = "Connection failed";
      isSearching = false;
      _stopTimersOnly();
      notifyListeners();
    }
  }

  void switchToBackground() {
    if (!isSearching) return;
    isBackgroundMode = true;
    onImmediateMatch = null;
    notifyListeners();
  }

  PendingMatch? consumePendingMatch() {
    final m = pendingMatch;
    pendingMatch = null;
    pendingSecondsLeft = 0;
    _bannerTimer?.cancel();
    _bannerTimer = null;
    notifyListeners();
    return m;
  }

  void declinePendingMatch() {
    pendingMatch = null;
    pendingSecondsLeft = 0;
    _bannerTimer?.cancel();
    _bannerTimer = null;
    notifyListeners();
  }

  void cancelSearch({bool silent = false}) {
    final bool wasSearching = isSearching;
    _postCancelRefreshTimer?.cancel();
    _postCancelRefreshTimer = null;

    if (wasSearching && _lobbyChannel != null) {
      try {
        _lobbyChannel!.sink.add(jsonEncode({"type": "leave"}));
      } catch (_) {}
    }

    _stopSocketOnly();
    isSearching = false;
    isBackgroundMode = false;
    waitSeconds = 0;
    onImmediateMatch = null;

    if (wasSearching) {
      // Optimistically update counts immediately so UI never lags on stale "1 online"
      if (waitingCount > 0) {
        waitingCount = max(0, waitingCount - 1);
      }
      onlineCount = waitingCount + activeMatches * 2;
      _postCancelRefreshTimer = Timer(const Duration(milliseconds: 300), () {
        if (!_disposed && !isSearching) {
          refreshLobbyStatus();
        }
      });
    }

    if (!silent) {
      statusMessage = "Search cancelled";
      notifyListeners();
    } else if (wasSearching) {
      notifyListeners();
    }
  }

  void _updateCountsFromData(Map<String, dynamic> data) {
    bool changed = false;
    if (data["waitingCount"] != null) {
      waitingCount = (data["waitingCount"] as num).toInt();
      changed = true;
    }
    if (data["activeMatches"] != null) {
      activeMatches = (data["activeMatches"] as num).toInt();
      changed = true;
    }
    if (data["onlineCount"] != null) {
      onlineCount = (data["onlineCount"] as num).toInt();
      changed = true;
    }
    if (changed) notifyListeners();
  }

  void _stopTimersOnly() {
    _waitTimer?.cancel();
    _waitTimer = null;
    _pingTimer?.cancel();
    _pingTimer = null;
  }

  void _stopSocketOnly() {
    _stopTimersOnly();
    try {
      _lobbyChannel?.sink.close();
    } catch (_) {}
    _lobbyChannel = null;
  }

  @override
  void dispose() {
    _disposed = true;
    _presenceTimer?.cancel();
    _bannerTimer?.cancel();
    _postCancelRefreshTimer?.cancel();
    _stopSocketOnly();
    super.dispose();
  }
}
