import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../domain/game_controller.dart';
import '../domain/matchmaking_service.dart';
import '../domain/shop.dart';
import '../domain/sound_service.dart';
import '../utils/web_interop.dart';
import 'leaderboard_dialog.dart';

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
  int _privateMaxPlayers = 2;

  final TextEditingController _joinAsyncCtrl = TextEditingController();
  bool _loadingAsync = false;
  String? _asyncError;
  List<Map<String, dynamic>> _asyncGames = [];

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
      maxPlayers: _privateMaxPlayers,
    );
    Navigator.pop(context);
    widget.onOpenGameScreen();
  }

  void _joinPrivateRoom() {
    final code = _joinRoomCtrl.text.trim();
    if (!RegExp(r'^\d{4}$').hasMatch(code)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Please enter a 4-digit room code.")),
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
                  const LeaderboardView(),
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
  // TAB 1: QUICK MATCH + PLAY AI WHILE WAITING
  // --------------------------------------------------------------------------
  Widget _buildQuickMatchTab(MatchmakingService mm) {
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
                  "Share a 4-digit code or direct link for 2–4 players.",
                  style: TextStyle(color: Colors.white70, fontSize: 12),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    ...[
                      ("2P (1v1)", 2, const Color(0xFF56AFC1), Colors.white),
                      ("3P FFA", 3, const Color(0xFF34D399), const Color(0xFF0E231D)),
                      ("4P FFA", 4, const Color(0xFFC084FC), const Color(0xFF1F1131)),
                    ].asMap().entries.map((entry) {
                      final i = entry.key;
                      final item = entry.value;
                      final selected = _privateMaxPlayers == item.$2;
                      return Expanded(
                        child: Padding(
                          padding: EdgeInsets.only(right: i == 2 ? 0 : 6),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(10),
                            onTap: () =>
                                setState(() => _privateMaxPlayers = item.$2),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                vertical: 8,
                                horizontal: 6,
                              ),
                              decoration: BoxDecoration(
                                color: selected
                                    ? item.$3
                                    : const Color(0xFF121C24),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: selected ? item.$3 : Colors.white24,
                                ),
                              ),
                              child: Center(
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    item.$1,
                                    maxLines: 1,
                                    style: TextStyle(
                                      color: selected
                                          ? item.$4
                                          : Colors.white70,
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    }),
                  ],
                ),
                const SizedBox(height: 8),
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
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                          ],
                          maxLength: 4,
                          onSubmitted: (_) => _joinPrivateRoom(),
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                            letterSpacing: 3.0,
                          ),
                          decoration: InputDecoration(
                            hintText: "e.g. 4829",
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
}
