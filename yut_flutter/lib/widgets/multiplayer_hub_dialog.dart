import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../domain/computer.dart';
import '../domain/game_controller.dart';
import '../domain/matchmaking_service.dart';
import '../domain/shop.dart';
import '../domain/sound_service.dart';
import '../utils/web_interop.dart';

class MultiplayerHubDialog extends StatefulWidget {
  final GameController controller;
  final void Function() onOpenGameScreen;
  final void Function(String minVersion) onOutdatedClient;

  const MultiplayerHubDialog({
    super.key,
    required this.controller,
    required this.onOpenGameScreen,
    required this.onOutdatedClient,
  });

  @override
  State<MultiplayerHubDialog> createState() => _MultiplayerHubDialogState();
}

class _MultiplayerHubDialogState extends State<MultiplayerHubDialog>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  final TextEditingController _joinRoomCtrl = TextEditingController();
  int _privateTargetScore = 4;

  final TextEditingController _joinAsyncCtrl = TextEditingController();
  final TextEditingController _firstNameCtrl = TextEditingController();
  bool _editingFirstName = false;
  bool _loadingAsync = false;
  String? _asyncError;
  List<Map<String, dynamic>> _asyncGames = [];

  bool _loadingLeaderboard = false;
  String? _leaderboardError;
  List<Map<String, dynamic>> _leaderboardEntries = [];
  Map<String, dynamic>? _myLeaderboardEntry;
  int? _myRank;

  bool _didTriggerOutdated = false;
  bool _navigatedToMatch = false;
  MatchmakingService? _mmRef;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
    _tabController.addListener(() {
      if (_tabController.index == 2 && _asyncGames.isEmpty && !_loadingAsync) {
        _loadAsyncGames();
      } else if (_tabController.index == 3 &&
          _leaderboardEntries.isEmpty &&
          !_loadingLeaderboard) {
        _loadLeaderboard();
      }
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _mmRef = context.read<MatchmakingService>();
        _mmRef!.refreshLobbyStatus();
      }
    });
  }

  @override
  void dispose() {
    // If user dismissed dialog while foreground-searching (not background mode), leave queue immediately!
    final mm = _mmRef;
    if (!_navigatedToMatch &&
        mm != null &&
        mm.isSearching &&
        !mm.isBackgroundMode) {
      Future.microtask(() => mm.cancelSearch(silent: true));
    }
    _tabController.dispose();
    _joinRoomCtrl.dispose();
    _joinAsyncCtrl.dispose();
    _firstNameCtrl.dispose();
    super.dispose();
  }

  String _formatElapsed(int seconds) {
    final m = seconds ~/ 60;
    final s = seconds % 60;
    return "$m:${s.toString().padLeft(2, '0')}";
  }

  void _startQuickMatch(MatchmakingService mm) {
    SoundService.instance.play("tap");
    mm.startSearch(
      background: false,
      onMatch: (match) {
        if (!mounted) return;
        _navigatedToMatch = true;
        widget.controller.configureOnlineMatch(
          roomId: match.roomId,
          playerIndex: match.playerIndex,
          privateRoom: false,
        );
        Navigator.pop(context);
        widget.onOpenGameScreen();
      },
    );
  }

  void _playAiWhileWaiting(MatchmakingService mm) {
    SoundService.instance.play("tap");
    if (!mm.isSearching) {
      mm.startSearch(background: true);
    } else {
      mm.switchToBackground();
    }
    widget.controller.configureOfflineSinglePlayer(
      difficulty: Shop.instance.getPreferredAiDifficulty(),
      targetPieces: 4,
      playerName: Shop.instance.getDisplayName(),
    );
    Navigator.pop(context);
    widget.onOpenGameScreen();
  }

  void _startBotBackfillMatch(MatchmakingService mm) {
    SoundService.instance.play("match", haptic: true);
    mm.cancelSearch(silent: true);

    final shop = Shop.instance;
    const botNames = [
      "Mina (Bot)",
      "Joon (Bot)",
      "Sora (Bot)",
      "Hana (Bot)",
      "Tae (Bot)",
      "Yuna (Bot)",
    ];
    final rand = Random();
    final botName = botNames[rand.nextInt(botNames.length)];

    final myAvatar = shop.getSelectedAnimals().first;
    final candidates = shop.costs.keys.where((a) => a != myAvatar).toList();
    final botAvatar = candidates[rand.nextInt(candidates.length)];
    shop.changeAvatar(1, botAvatar);

    widget.controller.configureOfflineSinglePlayer(
      difficulty: AiDifficulty.normal,
      targetPieces: 4,
      playerName: shop.getDisplayName(),
      botBackfill: true,
      botName: botName,
    );
    Navigator.pop(context);
    widget.onOpenGameScreen();
  }

  void _createPrivateRoom() {
    SoundService.instance.play("tap");
    context.read<MatchmakingService>().cancelSearch(silent: true);
    final code = MatchmakingService.generatePrivateRoomCode();
    widget.controller.configureOnlineMatch(
      roomId: code,
      playerIndex: 0,
      privateRoom: true,
      targetPieces: _privateTargetScore,
      startWaiting: true,
    );
    Navigator.pop(context);
    widget.onOpenGameScreen();
  }

  void _joinPrivateRoom() {
    final code = _joinRoomCtrl.text.trim().toUpperCase();
    if (code.length < 4) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Please enter a valid room code.")),
      );
      return;
    }
    SoundService.instance.play("tap");
    context.read<MatchmakingService>().cancelSearch(silent: true);
    widget.controller.configureOnlineMatch(
      roomId: code,
      playerIndex: -1,
      privateRoom: true,
      startWaiting: false,
    );
    Navigator.pop(context);
    widget.onOpenGameScreen();
  }

  Future<void> _loadAsyncGames() async {
    setState(() {
      _loadingAsync = true;
      _asyncError = null;
    });
    try {
      final games = await Shop.instance.listAsyncGames();
      if (mounted) {
        setState(() {
          _asyncGames = games;
          _loadingAsync = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _asyncError = e.toString().replaceAll("Exception:", "").trim();
          _loadingAsync = false;
        });
      }
    }
  }

  Future<void> _createAsyncMatch() async {
    setState(() {
      _loadingAsync = true;
      _asyncError = null;
    });
    try {
      final game = await Shop.instance.createAsyncGame(targetScore: 4);
      final code = game["code"].toString();
      final link = "${getShareBaseUrl()}/?async=$code";
      await Clipboard.setData(ClipboardData(text: link));
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content:
                Text("Turn-based match $code created! Invite link copied.")),
      );
      widget.controller.configureAsyncMatch(game);
      Navigator.pop(context);
      widget.onOpenGameScreen();
    } catch (e) {
      if (mounted) {
        setState(() {
          _asyncError = e.toString().replaceAll("Exception:", "").trim();
          _loadingAsync = false;
        });
      }
    }
  }

  Future<void> _joinAsyncMatch() async {
    final code = _joinAsyncCtrl.text.trim().toUpperCase();
    if (code.length < 4) return;
    setState(() {
      _loadingAsync = true;
      _asyncError = null;
    });
    try {
      final game = await Shop.instance.joinAsyncGame(code);
      if (!mounted) return;
      widget.controller.configureAsyncMatch(game);
      Navigator.pop(context);
      widget.onOpenGameScreen();
    } catch (e) {
      if (mounted) {
        setState(() {
          _asyncError = e.toString().replaceAll("Exception:", "").trim();
          _loadingAsync = false;
        });
      }
    }
  }

  void _openExistingAsyncMatch(Map<String, dynamic> game) {
    SoundService.instance.play("tap");
    widget.controller.configureAsyncMatch(game);
    Navigator.pop(context);
    widget.onOpenGameScreen();
  }

  Future<void> _loadLeaderboard() async {
    setState(() {
      _loadingLeaderboard = true;
      _leaderboardError = null;
    });
    try {
      await Shop.instance.submitLeaderboardEntry();
      final data = await Shop.instance.fetchLeaderboard();
      if (mounted) {
        setState(() {
          _leaderboardEntries =
              ((data["entries"] as List?) ?? []).cast<Map<String, dynamic>>();
          _myLeaderboardEntry = data["myEntry"] as Map<String, dynamic>?;
          _myRank = (data["myRank"] as num?)?.toInt();
          _loadingLeaderboard = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _leaderboardError = e.toString().replaceAll("Exception:", "").trim();
          _loadingLeaderboard = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final mm = context.watch<MatchmakingService>();
    final media = MediaQuery.of(context);
    final availHeight = media.size.height - media.viewInsets.bottom;
    final dialogHeight = min(400.0, max(240.0, availHeight * 0.56));
    final dialogWidth = min(media.size.width - 28, 460.0);

    if (mm.outdatedMinVersion != null && !_didTriggerOutdated) {
      _didTriggerOutdated = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          Navigator.pop(context);
          widget.onOutdatedClient(mm.outdatedMinVersion!);
        }
      });
    }

    return AlertDialog(
      backgroundColor: const Color(0xFF22313F),
      insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 18),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      titlePadding: const EdgeInsets.fromLTRB(16, 16, 14, 4),
      contentPadding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
      title: Row(
        children: [
          const Icon(Icons.public, color: Colors.cyanAccent, size: 22),
          const SizedBox(width: 8),
          const Expanded(
            child: Text(
              "Online Hub",
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 18,
              ),
            ),
          ),
          const SizedBox(width: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
            decoration: BoxDecoration(
              color: mm.waitingCount > 0
                  ? Colors.greenAccent.withValues(alpha: 0.2)
                  : Colors.white10,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: mm.waitingCount > 0
                    ? Colors.greenAccent
                    : Colors.white24,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.circle,
                  size: 7,
                  color: mm.waitingCount > 0
                      ? Colors.greenAccent
                      : Colors.cyanAccent,
                ),
                const SizedBox(width: 5),
                Text(
                  mm.waitingCount > 0
                      ? "${mm.waitingCount} waiting!"
                      : "${mm.onlineCount} online",
                  style: TextStyle(
                    color: mm.waitingCount > 0
                        ? Colors.greenAccent
                        : Colors.white70,
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: dialogWidth,
        height: dialogHeight,
        child: Column(
          children: [
            TabBar(
              controller: _tabController,
              isScrollable: false,
              indicatorColor: Colors.cyanAccent,
              labelColor: Colors.cyanAccent,
              unselectedLabelColor: Colors.white60,
              labelStyle: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.bold,
              ),
              labelPadding: EdgeInsets.zero,
              tabs: const [
                Tab(icon: Icon(Icons.bolt, size: 18), text: "Quick"),
                Tab(icon: Icon(Icons.link, size: 18), text: "Friend"),
                Tab(icon: Icon(Icons.schedule, size: 18), text: "Async"),
                Tab(icon: Icon(Icons.leaderboard, size: 18), text: "Ranks"),
              ],
            ),
            const SizedBox(height: 10),
            Expanded(
              child: TabBarView(
                controller: _tabController,
                children: [
                  _buildQuickMatchTab(mm),
                  _buildFriendRoomTab(),
                  _buildAsyncTab(),
                  _buildLeaderboardTab(),
                ],
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(
            mm.isSearching && mm.isBackgroundMode ? "MINIMIZE" : "CLOSE",
            style: const TextStyle(color: Colors.white70),
          ),
        ),
      ],
    );
  }

  // --------------------------------------------------------------------------
  // TAB 1: QUICK MATCH + PLAY AI WHILE WAITING + 18s BOT BACKFILL
  // --------------------------------------------------------------------------
  Widget _buildQuickMatchTab(MatchmakingService mm) {
    final showBotOffer = mm.isSearching && mm.waitSeconds >= 18;

    return SingleChildScrollView(
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: const Color(0xFF1A2630),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.cyan.withValues(alpha: 0.25)),
        ),
        child: Column(
          children: [
            if (mm.isSearching) ...[
              const SizedBox(height: 4),
              const CircularProgressIndicator(color: Colors.cyanAccent),
              const SizedBox(height: 12),
              Text(
                "${mm.statusMessage} (${_formatElapsed(mm.waitSeconds)})",
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 13.5,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 4),
              const Text(
                "Win: +5 coins • Loss: +2 coins",
                style: TextStyle(color: Colors.amberAccent, fontSize: 12),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF56AFC1),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                        vertical: 11, horizontal: 12),
                  ),
                  icon: const Icon(Icons.smart_toy, size: 18),
                  label: const FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      "Play vs AI While Waiting",
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                  onPressed: () => _playAiWhileWaiting(mm),
                ),
              ),
              const SizedBox(height: 8),
              if (showBotOffer)
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF27AE60),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                          vertical: 11, horizontal: 12),
                    ),
                    icon: const Icon(Icons.flash_on, size: 18),
                    label: const FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        "Play Online Bot (+5/+2 Coins)",
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                    onPressed: () => _startBotBackfillMatch(mm),
                  ),
                )
              else
                Text(
                  "Online bot match unlocks in ${18 - mm.waitSeconds}s if quiet",
                  style: const TextStyle(color: Colors.white54, fontSize: 11),
                  textAlign: TextAlign.center,
                ),
              const SizedBox(height: 6),
              TextButton(
                onPressed: () => mm.cancelSearch(),
                child: const Text(
                  "Cancel Search",
                  style: TextStyle(color: Colors.redAccent),
                ),
              ),
            ] else ...[
              const Icon(Icons.sports_esports,
                  color: Colors.cyanAccent, size: 38),
              const SizedBox(height: 6),
              const Text(
                "Real-Time 1v1 Quick Match",
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 15.5,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 4),
              Text(
                mm.waitingCount > 0
                    ? "Someone is waiting right now — jump in!"
                    : "Play AI while queued or invite a friend anytime.",
                style: TextStyle(
                  color: mm.waitingCount > 0
                      ? Colors.greenAccent
                      : Colors.white70,
                  fontSize: 12,
                ),
                textAlign: TextAlign.center,
              ),
              if (mm.errorMessage != null) ...[
                const SizedBox(height: 8),
                Text(
                  mm.errorMessage!,
                  style: const TextStyle(color: Colors.redAccent, fontSize: 12),
                  textAlign: TextAlign.center,
                ),
              ],
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF56AFC1),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                        vertical: 12, horizontal: 12),
                  ),
                  icon: const Icon(Icons.search, size: 18),
                  label: const FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      "FIND ONLINE MATCH",
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                  onPressed: () => _startQuickMatch(mm),
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.cyanAccent,
                    side: BorderSide(
                        color: Colors.cyanAccent.withValues(alpha: 0.5)),
                    padding: const EdgeInsets.symmetric(
                        vertical: 10, horizontal: 12),
                  ),
                  icon: const Icon(Icons.smart_toy, size: 18),
                  label: const FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text("Play AI While Queued"),
                  ),
                  onPressed: () => _playAiWhileWaiting(mm),
                ),
              ),
              const SizedBox(height: 4),
              TextButton(
                onPressed: () => _startBotBackfillMatch(mm),
                child: const Text(
                  "Instant Match vs Online Bot",
                  style: TextStyle(color: Colors.amberAccent, fontSize: 12),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  // --------------------------------------------------------------------------
  // TAB 2: PRIVATE ROOM CODE + SHAREABLE INVITE LINK
  // --------------------------------------------------------------------------
  Widget _buildFriendRoomTab() {
    Widget modePill(String label, int val, Color activeBg, Color activeFg) {
      final selected = _privateTargetScore == val;
      return Expanded(
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () => setState(() => _privateTargetScore = val),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
            decoration: BoxDecoration(
              color: selected ? activeBg : const Color(0xFF121C24),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: selected ? activeBg : Colors.white24,
              ),
            ),
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  maxLines: 1,
                  style: TextStyle(
                    color: selected ? activeFg : Colors.white70,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(13),
            decoration: BoxDecoration(
              color: const Color(0xFF1A2630),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.amber.withValues(alpha: 0.25)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  "Host a Private Room",
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 14.5,
                  ),
                ),
                const SizedBox(height: 3),
                const Text(
                  "Share a 6-letter code or direct link with a friend.",
                  style: TextStyle(color: Colors.white70, fontSize: 12),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    modePill("Standard (4)", 4, const Color(0xFF56AFC1),
                        Colors.white),
                    const SizedBox(width: 8),
                    modePill(
                        "Blitz (3)", 3, Colors.orangeAccent, Colors.black),
                  ],
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF27AE60),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 11),
                    ),
                    icon: const Icon(Icons.add_link, size: 18),
                    label: const FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        "CREATE FRIEND ROOM",
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                    onPressed: _createPrivateRoom,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(13),
            decoration: BoxDecoration(
              color: const Color(0xFF1A2630),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.white12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  "Join with Room Code",
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 14.5,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 44,
                        child: TextField(
                          controller: _joinRoomCtrl,
                          textCapitalization: TextCapitalization.characters,
                          maxLength: 10,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                            letterSpacing: 1.8,
                          ),
                          decoration: InputDecoration(
                            hintText: "e.g. K7M2P9",
                            hintStyle: const TextStyle(
                              color: Colors.white38,
                              letterSpacing: 1,
                              fontSize: 13,
                            ),
                            counterText: "",
                            filled: true,
                            fillColor: const Color(0xFF121C24),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                              borderSide: BorderSide.none,
                            ),
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      height: 44,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF56AFC1),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        onPressed: _joinPrivateRoom,
                        child: const Text(
                          "JOIN",
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // --------------------------------------------------------------------------
  // TAB 3: ASYNC / TURN-BASED MATCHES (Clean 2-row toolbar — zero overflow!)
  // --------------------------------------------------------------------------
  Widget _buildAsyncTab() {
    final myId = Shop.instance.getPlayerId();

    return Column(
      children: [
        // Row 1: Create + Refresh
        Row(
          children: [
            Expanded(
              child: SizedBox(
                height: 38,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF27AE60),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  icon: const Icon(Icons.add, size: 17),
                  label: const FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      "New Turn-Based Match",
                      style:
                          TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                    ),
                  ),
                  onPressed: _loadingAsync ? null : _createAsyncMatch,
                ),
              ),
            ),
            const SizedBox(width: 8),
            SizedBox(
              width: 38,
              height: 38,
              child: Material(
                color: const Color(0xFF1A2630),
                borderRadius: BorderRadius.circular(10),
                child: InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: _loadingAsync ? null : _loadAsyncGames,
                  child: const Icon(Icons.refresh,
                      color: Colors.white70, size: 19),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        // Row 2: Join by Code
        Row(
          children: [
            Expanded(
              child: SizedBox(
                height: 38,
                child: TextField(
                  controller: _joinAsyncCtrl,
                  textCapitalization: TextCapitalization.characters,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1.4,
                  ),
                  decoration: InputDecoration(
                    hintText: "Join by match code...",
                    hintStyle: const TextStyle(
                      color: Colors.white38,
                      fontSize: 12,
                      letterSpacing: 0.4,
                    ),
                    filled: true,
                    fillColor: const Color(0xFF121C24),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide.none,
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            SizedBox(
              height: 38,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF56AFC1),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                onPressed: _loadingAsync ? null : _joinAsyncMatch,
                child: const Text(
                  "JOIN",
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (_asyncError != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text(
              _asyncError!,
              style: const TextStyle(color: Colors.redAccent, fontSize: 12),
              textAlign: TextAlign.center,
            ),
          ),
        Expanded(
          child: _loadingAsync
              ? const Center(
                  child: CircularProgressIndicator(color: Colors.cyanAccent))
              : _asyncGames.isEmpty
                  ? const Center(
                      child: Padding(
                        padding: EdgeInsets.symmetric(horizontal: 12),
                        child: Text(
                          "No turn-based matches yet!\nCreate one and share the link so friends can take turns anytime.",
                          style: TextStyle(color: Colors.white60, fontSize: 12.5),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    )
                  : ListView.builder(
                      itemCount: _asyncGames.length,
                      itemBuilder: (ctx, i) {
                        final g = _asyncGames[i];
                        final isP1 = g["p1Id"] == myId;
                        final mySeat = isP1 ? 0 : 1;
                        final oppName = isP1
                            ? (g["p2Name"] ?? "Waiting for friend...")
                            : (g["p1Name"] ?? "Player 1");
                        final status = (g["status"] ?? "waiting").toString();
                        final turn = (g["turn"] as num?)?.toInt() ?? 0;
                        final isMyTurn = status != "finished" && turn == mySeat;
                        final code = g["code"].toString();

                        return InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () => _openExistingAsyncMatch(g),
                          child: Container(
                            margin: const EdgeInsets.only(bottom: 8),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 11,
                              vertical: 9,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFF1A2630),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: isMyTurn
                                    ? Colors.greenAccent.withValues(alpha: 0.4)
                                    : Colors.white10,
                              ),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              "vs. $oppName",
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontWeight: FontWeight.bold,
                                                fontSize: 13.5,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 7,
                                              vertical: 2,
                                            ),
                                            decoration: BoxDecoration(
                                              color: status == "finished"
                                                  ? Colors.white12
                                                  : (isMyTurn
                                                      ? Colors.greenAccent
                                                          .withValues(
                                                              alpha: 0.2)
                                                      : Colors.amber.withValues(
                                                          alpha: 0.15)),
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                            ),
                                            child: Text(
                                              status == "finished"
                                                  ? "DONE"
                                                  : (isMyTurn
                                                      ? "YOUR TURN"
                                                      : "WAITING"),
                                              style: TextStyle(
                                                color: status == "finished"
                                                    ? Colors.white54
                                                    : (isMyTurn
                                                        ? Colors.greenAccent
                                                        : Colors.amberAccent),
                                                fontSize: 9.5,
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        "$code • ${g["lastSummary"] ?? ""}",
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          color: Colors.white60,
                                          fontSize: 11,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 6),
                                InkWell(
                                  borderRadius: BorderRadius.circular(8),
                                  onTap: () async {
                                    final messenger =
                                        ScaffoldMessenger.of(context);
                                    final link =
                                        "${getShareBaseUrl()}/?async=$code";
                                    await Clipboard.setData(
                                        ClipboardData(text: link));
                                    if (mounted) {
                                      messenger.showSnackBar(
                                        SnackBar(
                                          content: Text(
                                              "Copied async link for $code!"),
                                        ),
                                      );
                                    }
                                  },
                                  child: const Padding(
                                    padding: EdgeInsets.all(6),
                                    child: Icon(
                                      Icons.copy,
                                      color: Colors.cyanAccent,
                                      size: 18,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
        ),
      ],
    );
  }

  // --------------------------------------------------------------------------
  // TAB 4: GLOBAL LEADERBOARD (FIRST NAME ONLY, NO ACCOUNTS)
  // --------------------------------------------------------------------------
  Future<void> _saveLeaderboardFirstName() async {
    final saved = Shop.instance.setFirstName(_firstNameCtrl.text);
    _firstNameCtrl.text = saved;
    setState(() => _editingFirstName = false);
    await _loadLeaderboard();
  }

  Widget _buildLeaderboardTab() {
    final shop = Shop.instance;
    final myId = shop.getPlayerId();
    final myDisplayName = shop.getDisplayName();
    final isMeInTopList = _leaderboardEntries.any(
      (row) =>
          row["is_me"] == true ||
          (row["player_id"] != null && row["player_id"] == myId),
    );

    return Column(
      children: [
        Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(
            color: const Color(0xFF1A2630),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: _editingFirstName
                  ? Colors.cyanAccent.withValues(alpha: 0.65)
                  : Colors.white12,
            ),
          ),
          child: _editingFirstName
              ? Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 34,
                        child: TextField(
                          controller: _firstNameCtrl,
                          autofocus: true,
                          maxLength: 16,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                          ),
                          decoration: InputDecoration(
                            hintText: "First name only",
                            hintStyle: const TextStyle(
                              color: Colors.white38,
                              fontSize: 12,
                            ),
                            counterText: "",
                            isDense: true,
                            filled: true,
                            fillColor: const Color(0xFF121C24),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(8),
                              borderSide: BorderSide.none,
                            ),
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 8,
                            ),
                          ),
                          onSubmitted: (_) => _saveLeaderboardFirstName(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    SizedBox(
                      height: 34,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF56AFC1),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        onPressed: _saveLeaderboardFirstName,
                        child: const Text(
                          "SAVE",
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 11.5,
                          ),
                        ),
                      ),
                    ),
                  ],
                )
              : Row(
                  children: [
                    const Icon(Icons.badge_outlined,
                        color: Colors.cyanAccent, size: 17),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Text(
                        "First Name: $myDisplayName",
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 12.5,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: () {
                        _firstNameCtrl.text =
                            shop.hasCustomFirstName() ? myDisplayName : "";
                        setState(() => _editingFirstName = true);
                      },
                      child: const Padding(
                        padding:
                            EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.edit,
                                color: Colors.cyanAccent, size: 14),
                            SizedBox(width: 3),
                            Text(
                              "Edit",
                              style: TextStyle(
                                color: Colors.cyanAccent,
                                fontSize: 11.5,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
        ),
        if (_myLeaderboardEntry != null && !isMeInTopList)
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.cyanAccent.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(12),
              border:
                  Border.all(color: Colors.cyanAccent.withValues(alpha: 0.45)),
            ),
            child: Row(
              children: [
                Text(
                  "#${_myRank ?? '-'}",
                  style: const TextStyle(
                    color: Colors.amberAccent,
                    fontWeight: FontWeight.w900,
                    fontSize: 15,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    "${_myLeaderboardEntry!["name"]} (You)",
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 13.5,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  "${_myLeaderboardEntry!["rating"]} pts",
                  style: const TextStyle(
                    color: Colors.cyanAccent,
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
        Expanded(
          child: _loadingLeaderboard
              ? const Center(
                  child: CircularProgressIndicator(color: Colors.cyanAccent))
              : _leaderboardError != null
                  ? Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            _leaderboardError!,
                            style: const TextStyle(color: Colors.white70),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 8),
                          TextButton(
                            onPressed: _loadLeaderboard,
                            child: const Text(
                              "Retry",
                              style: TextStyle(color: Colors.cyanAccent),
                            ),
                          ),
                        ],
                      ),
                    )
                  : _leaderboardEntries.isEmpty
                      ? const Center(
                          child: Text(
                            "Play a match to claim #1 on the leaderboard!",
                            style: TextStyle(color: Colors.white70),
                            textAlign: TextAlign.center,
                          ),
                        )
                      : ListView.builder(
                          itemCount: _leaderboardEntries.length,
                          itemBuilder: (ctx, i) {
                            final row = _leaderboardEntries[i];
                            final isMe = row["is_me"] == true ||
                                (row["player_id"] != null &&
                                    row["player_id"] == myId);
                            final avatar = (row["avatar"] ?? "Seal").toString();

                            return Container(
                              margin: const EdgeInsets.only(bottom: 6),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                color: isMe
                                    ? const Color(0xFF284255)
                                    : const Color(0xFF1A2630),
                                borderRadius: BorderRadius.circular(10),
                                border: isMe
                                    ? Border.all(
                                        color: Colors.cyanAccent
                                            .withValues(alpha: 0.45),
                                      )
                                    : null,
                              ),
                              child: Row(
                                children: [
                                  SizedBox(
                                    width: 28,
                                    child: Center(
                                      child: i < 3
                                          ? Icon(
                                              Icons.emoji_events,
                                              size: 18,
                                              color: i == 0
                                                  ? const Color(0xFFF1C40F)
                                                  : (i == 1
                                                      ? const Color(0xFFBDC3C7)
                                                      : const Color(0xFFCD7F32)),
                                            )
                                          : Text(
                                              "#${i + 1}",
                                              style: const TextStyle(
                                                color: Colors.white70,
                                                fontSize: 12,
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                    ),
                                  ),
                                  Image.asset(
                                    Shop.instance.getIconImagePath(avatar),
                                    width: 26,
                                    height: 26,
                                    errorBuilder: (_, _, _) => const Icon(
                                      Icons.pets,
                                      color: Colors.white,
                                      size: 20,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          "${row["name"] ?? "Player"}${isMe ? " (You)" : ""}",
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            color: isMe
                                                ? Colors.cyanAccent
                                                : Colors.white,
                                            fontWeight: FontWeight.bold,
                                            fontSize: 13,
                                          ),
                                        ),
                                        Text(
                                          "Online: ${row["online_wins"] ?? 0}W • AI: ${row["ai_wins"] ?? 0}W",
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            color: Colors.white54,
                                            fontSize: 10.5,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    "${row["rating"] ?? 1000}",
                                    style: const TextStyle(
                                      color: Colors.amberAccent,
                                      fontWeight: FontWeight.w900,
                                      fontSize: 14,
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
        ),
      ],
    );
  }
}
