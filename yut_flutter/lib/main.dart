import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:web_socket_channel/web_socket_channel.dart';
import 'domain/board.dart';
import 'domain/game_controller.dart';
import 'domain/matchmaking_service.dart';
import 'domain/shop.dart';
import 'domain/sound_service.dart';
import 'utils/web_interop.dart';
import 'widgets/ambient_board_particles.dart';
import 'widgets/animal_preview_dialog.dart';
import 'widgets/emote_bar.dart';
import 'widgets/leaderboard_dialog.dart';
import 'widgets/match_found_banner.dart';
import 'widgets/more_games_promo.dart';
import 'widgets/move_path_painter.dart';
import 'widgets/multiplayer_hub_dialog.dart';
import 'widgets/offline_setup_dialog.dart';
import 'widgets/piece_move_overlay.dart';
import 'widgets/profile_quests_dialog.dart';
import 'widgets/shop_hub_dialog.dart';
import 'widgets/snow_overlay.dart';
import 'widgets/sticks_roll_overlay.dart';

void updateMusicPlayback() {
  bool enabled = Shop.instance.getSoundEnabled();
  if (enabled) {
    playBackgroundMusic();
  } else {
    pauseBackgroundMusic();
  }
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Shop.instance.initializeShop();
  runApp(
    const GlobalErrorBoundary(
      child: YutApp(),
    ),
  );
}

// ============================================================================
// USER-FRIENDLY CRASH RECOVERY BOUNDARY
// ============================================================================
class GlobalErrorBoundary extends StatefulWidget {
  final Widget child;
  const GlobalErrorBoundary({super.key, required this.child});

  @override
  State<GlobalErrorBoundary> createState() => _GlobalErrorBoundaryState();
}

class _GlobalErrorBoundaryState extends State<GlobalErrorBoundary> {
  String? _error;
  String? _stackTrace;
  bool _showDetails = false;

  @override
  void initState() {
    super.initState();

    ErrorWidget.builder = (FlutterErrorDetails details) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _error == null) {
          setState(() {
            _error = details.exception.toString();
            _stackTrace = details.stack.toString();
          });
        }
      });
      return const SizedBox();
    };

    FlutterError.onError = (FlutterErrorDetails details) {
      FlutterError.presentError(details);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _error == null) {
          setState(() {
            _error = details.exception.toString();
            _stackTrace = details.stack.toString();
          });
        }
      });
    };

    ui.PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _error == null) {
          setState(() {
            _error = error.toString();
            _stackTrace = stack.toString();
          });
        }
      });
      return true;
    };
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      return MaterialApp(
        title: 'Yut Game - Recovery',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          brightness: Brightness.dark,
          scaffoldBackgroundColor: const Color(0xFF1E262C),
        ),
        home: Scaffold(
          body: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Card(
                    color: const Color(0xFF243442),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: SingleChildScrollView(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.error_outline_rounded,
                              color: Colors.amberAccent,
                              size: 52,
                            ),
                            const SizedBox(height: 12),
                            const Text(
                              "Oops! Something hiccupped",
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 20,
                              ),
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 8),
                            const Text(
                              "Your coins and unlocked avatars are safely saved. Tap below to restart the game.",
                              style: TextStyle(
                                color: Colors.white70,
                                fontSize: 13,
                                height: 1.4,
                              ),
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 20),
                            SizedBox(
                              width: double.infinity,
                              child: ElevatedButton.icon(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: const Color(0xFF56AFC1),
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 12,
                                  ),
                                ),
                                icon: const Icon(Icons.refresh),
                                label: const Text(
                                  "RESTART GAME",
                                  style: TextStyle(fontWeight: FontWeight.bold),
                                ),
                                onPressed: () {
                                  if (kIsWeb) {
                                    reloadPage();
                                  } else {
                                    setState(() {
                                      _error = null;
                                      _stackTrace = null;
                                      _showDetails = false;
                                    });
                                  }
                                },
                              ),
                            ),
                            const SizedBox(height: 10),
                            TextButton(
                              onPressed: () {
                                setState(() => _showDetails = !_showDetails);
                              },
                              child: Text(
                                _showDetails
                                    ? "Hide Technical Details"
                                    : "Show Technical Details",
                                style: const TextStyle(
                                  color: Colors.white54,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                            if (_showDetails) ...[
                              const SizedBox(height: 8),
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: Colors.black26,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: SelectableText(
                                  "$_error\n\n${_stackTrace ?? ''}",
                                  style: const TextStyle(
                                    color: Colors.white60,
                                    fontSize: 10,
                                    fontFamily: 'monospace',
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }
    return widget.child;
  }
}

// ============================================================================
// ROOT APP WITH MULTI-PROVIDER & BACKGROUND MATCHMAKING BANNER
// ============================================================================
class YutApp extends StatefulWidget {
  const YutApp({super.key});

  @override
  State<YutApp> createState() => _YutAppState();
}

class _YutAppState extends State<YutApp> {
  final GlobalKey<NavigatorState> _navKey = GlobalKey<NavigatorState>();

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(
          create: (_) => GameController(isComputerPlaying: true),
        ),
        ChangeNotifierProvider(
          create: (_) => MatchmakingService(),
        ),
      ],
      child: Builder(
        builder: (rootContext) {
          return MaterialApp(
            navigatorKey: _navKey,
            title: kIsWeb
                ? 'Yut Game – Play Yut Nori (윷놀이) Korean Board Game Online'
                : 'Yut Game',
            debugShowCheckedModeBanner: false,
            theme: ThemeData(
              brightness: Brightness.dark,
              primaryColor: const Color(0xFF56AFC1),
              scaffoldBackgroundColor: const Color(0xFF1E262C),
              fontFamily: 'Roboto',
            ),
            builder: (context, child) {
              return GlobalMatchmakingOverlay(
                onAcceptMatch: (match) {
                  final controller = rootContext.read<GameController>();
                  controller.configureOnlineMatch(
                    roomId: match.roomId,
                    playerIndex: match.playerIndex,
                    privateRoom: false,
                  );
                  _navKey.currentState?.pushAndRemoveUntil(
                    MaterialPageRoute(builder: (_) => const TitleScreen()),
                    (_) => false,
                  );
                  _navKey.currentState?.push(
                    MaterialPageRoute(builder: (_) => const GameScreen()),
                  );
                },
                child: child ?? const SizedBox.shrink(),
              );
            },
            home: const TitleScreen(),
          );
        },
      ),
    );
  }
}

// ============================================================================
// TITLE SCREEN
// ============================================================================
class TitleScreen extends StatefulWidget {
  const TitleScreen({super.key});

  @override
  State<TitleScreen> createState() => _TitleScreenState();
}

class _TitleScreenState extends State<TitleScreen> with WidgetsBindingObserver {
  bool _isMenuShifted = false;
  bool _handledDeepLink = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      updateMusicPlayback();
      if (kIsWeb) {
        try {
          removeLoader();
        } catch (_) {}
      }
      _checkIncomingInviteLinks();
      if (Shop.instance.isSyncEnabled()) {
        Shop.instance.syncWithCloud().then((synced) {
          if (synced && mounted) {
            setState(() {});
          }
        });
      }
    });
  }

  Future<void> _checkIncomingInviteLinks() async {
    if (_handledDeepLink || !mounted) return;
    _handledDeepLink = true;

    final roomCode = getInitialQueryParam("room").toUpperCase();
    final asyncCode = getInitialQueryParam("async").toUpperCase();

    if (roomCode.isNotEmpty) {
      clearUrlQueryParams();
      final controller = context.read<GameController>();
      controller.configureOnlineMatch(
        roomId: roomCode,
        playerIndex: -1, // auto-assign seat
        privateRoom: true,
      );
      if (!mounted) return;
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const GameScreen()),
      );
      return;
    }

    if (asyncCode.isNotEmpty) {
      clearUrlQueryParams();
      try {
        final game = await Shop.instance.joinAsyncGame(asyncCode);
        if (!mounted) return;
        final controller = context.read<GameController>();
        controller.configureAsyncMatch(game);
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const GameScreen()),
        );
      } catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              "Could not join turn-based match $asyncCode: ${e.toString().replaceAll('Exception:', '').trim()}",
            ),
          ),
        );
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden) {
      pauseBackgroundMusic();
    } else if (state == AppLifecycleState.resumed) {
      updateMusicPlayback();
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = Provider.of<GameController>(context);
    final mm = context.watch<MatchmakingService>();
    final shop = Shop.instance;
    final unclaimedQuests = shop.getUnclaimedQuestCount();

    final hour = DateTime.now().hour;
    String bgAsset = "assets/images/backgroundnoon.png";
    if (hour < 5 || hour >= 21) {
      bgAsset = "assets/images/backgroundnight.png";
    } else if ((hour >= 5 && hour < 9) || (hour >= 18 && hour < 21)) {
      bgAsset = "assets/images/backgrounddawn.png";
    }

    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: () => updateMusicPlayback(),
      child: Scaffold(
        body: Stack(
          children: [
            Positioned.fill(
              child: Image.asset(bgAsset, fit: BoxFit.cover),
            ),

            // Isolated RepaintBoundary Snow Animation (zero TitleScreen rebuilds!)
            const Positioned.fill(
              child: SnowOverlay(flakeCount: 40),
            ),

            SafeArea(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final compact = constraints.maxWidth < 365;
                  final logoHeight = min(140.0, max(72.0, constraints.maxHeight * 0.20));

                  return SingleChildScrollView(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight: constraints.maxHeight,
                      ),
                      child: Center(
                        child: Container(
                          width: min(constraints.maxWidth, 500),
                          padding: EdgeInsets.symmetric(
                            horizontal: compact ? 16 : 24,
                            vertical: 12,
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                            children: [
                              // Top Utility Bar: Profile/Quests + Coins + Matching Frosted Audio Pills
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: [
                                  InkWell(
                                    borderRadius: BorderRadius.circular(20),
                                    onTap: () {
                                      SoundService.instance.play("tap");
                                      showProfileAndQuestsDialog(
                                        context,
                                        onCoinsChanged: () => setState(() {}),
                                      );
                                    },
                                    child: Container(
                                      height: 38,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                      ),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFF1F2B34)
                                            .withValues(alpha: 0.88),
                                        borderRadius: BorderRadius.circular(20),
                                        border: Border.all(
                                          color: unclaimedQuests > 0
                                              ? Colors.amberAccent
                                              : Colors.white24,
                                        ),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Image.asset(
                                            shop.getIconImagePath(
                                              shop.getSelectedAnimals().first,
                                            ),
                                            width: 24,
                                            height: 24,
                                            errorBuilder: (_, _, _) =>
                                                const Icon(
                                              Icons.person,
                                              color: Colors.white,
                                              size: 20,
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                          const Icon(
                                            Icons.monetization_on,
                                            color: Colors.amberAccent,
                                            size: 16,
                                          ),
                                          const SizedBox(width: 3),
                                          Text(
                                            "${shop.getCoins()}",
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontWeight: FontWeight.bold,
                                              fontSize: 13,
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                          Stack(
                                            clipBehavior: Clip.none,
                                            children: [
                                              const Icon(
                                                Icons.emoji_events,
                                                color: Colors.amberAccent,
                                                size: 18,
                                              ),
                                              if (unclaimedQuests > 0)
                                                Positioned(
                                                  right: -4,
                                                  top: -4,
                                                  child: Container(
                                                    width: 9,
                                                    height: 9,
                                                    decoration:
                                                        const BoxDecoration(
                                                      color: Colors.redAccent,
                                                      shape: BoxShape.circle,
                                                    ),
                                                  ),
                                                ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  const Spacer(),
                                  _titleIconPill(
                                    icon: shop.getSfxEnabled()
                                        ? Icons.notifications_active
                                        : Icons.notifications_off,
                                    active: shop.getSfxEnabled(),
                                    tooltip: "Sound Effects",
                                    onTap: () {
                                      final next = !shop.getSfxEnabled();
                                      shop.setSfxEnabled(next);
                                      if (next) {
                                        SoundService.instance.play("tap");
                                      }
                                      setState(() {});
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(
                                        SnackBar(
                                          content: Text(
                                            next ? "SFX Enabled" : "SFX Muted",
                                          ),
                                          duration: const Duration(seconds: 1),
                                        ),
                                      );
                                    },
                                  ),
                                  const SizedBox(width: 8),
                                  _titleIconPill(
                                    icon: shop.getSoundEnabled()
                                        ? Icons.music_note
                                        : Icons.music_off,
                                    active: shop.getSoundEnabled(),
                                    tooltip: "Background Music",
                                    onTap: () {
                                      bool nextVal = !shop.getSoundEnabled();
                                      shop.setSoundEnabled(nextVal);
                                      updateMusicPlayback();
                                      setState(() {});
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(
                                        SnackBar(
                                          content: Text(
                                            nextVal
                                                ? "Music Unmuted"
                                                : "Music Muted",
                                          ),
                                          duration: const Duration(seconds: 1),
                                        ),
                                      );
                                    },
                                  ),
                                ],
                              ),

                              const SizedBox(height: 16),

                              // Game Logo
                              Hero(
                                tag: 'logo',
                                child: Container(
                                  height: logoHeight,
                                  decoration: const BoxDecoration(
                                    image: DecorationImage(
                                      image: AssetImage("assets/images/yut.png"),
                                      fit: BoxFit.contain,
                                    ),
                                  ),
                                ),
                              ),

                              const SizedBox(height: 16),

                              // Sliding Menu Panels
                              SizedBox(
                                height: 268,
                                child: Stack(
                                  children: [
                                    // Main Panel
                                    AnimatedPositioned(
                                      duration:
                                          const Duration(milliseconds: 360),
                                      curve: Curves.easeInOut,
                                      left: _isMenuShifted ? -500 : 0,
                                      right: _isMenuShifted ? 500 : 0,
                                      child: Column(
                                        children: [
                                          _menuButton(
                                            "START GAME",
                                            () {
                                              setState(
                                                  () => _isMenuShifted = true);
                                              mm.refreshLobbyStatus();
                                            },
                                            compact: compact,
                                          ),
                                          const SizedBox(height: 12),
                                          _menuButton(
                                            "SHOP & GACHA",
                                            () => showShopHubDialog(
                                              context,
                                              onChanged: () => setState(() {}),
                                            ),
                                            badgeText: shop
                                                .getActiveLimitedEventBadge(),
                                            compact: compact,
                                          ),
                                          const SizedBox(height: 12),
                                          Row(
                                            children: [
                                              Expanded(
                                                child: _menuButton(
                                                  "QUESTS",
                                                  () =>
                                                      showProfileAndQuestsDialog(
                                                    context,
                                                    onCoinsChanged: () =>
                                                        setState(() {}),
                                                  ),
                                                  badgeText: unclaimedQuests > 0
                                                      ? "$unclaimedQuests"
                                                      : null,
                                                  fontSize: compact ? 13.5 : 15,
                                                  compact: compact,
                                                ),
                                              ),
                                              const SizedBox(width: 10),
                                              Expanded(
                                                child: _menuButton(
                                                  "LEADERBOARD",
                                                  () => showLeaderboardDialog(
                                                      context),
                                                  fontSize: compact ? 13.5 : 15,
                                                  compact: compact,
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 12),
                                          Row(
                                            children: [
                                              Expanded(
                                                child: _menuButton(
                                                  "RULES",
                                                  () => _showHowToPlayDialog(
                                                      context),
                                                  isSecondary: true,
                                                  fontSize: compact ? 13.5 : 15,
                                                  compact: compact,
                                                ),
                                              ),
                                              const SizedBox(width: 10),
                                              Expanded(
                                                child: _menuButton(
                                                  "OPTIONS",
                                                  () => _showOptionsDialog(
                                                      context),
                                                  isSecondary: true,
                                                  fontSize: compact ? 13.5 : 15,
                                                  compact: compact,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),

                                    // Play Mode Panel
                                    AnimatedPositioned(
                                      duration:
                                          const Duration(milliseconds: 360),
                                      curve: Curves.easeInOut,
                                      left: _isMenuShifted ? 0 : 500,
                                      right: _isMenuShifted ? 0 : -500,
                                      child: Column(
                                        children: [
                                          _menuButton(
                                            "1 PLAYER (VS AI)",
                                            () async {
                                              final setup =
                                                  await showSinglePlayerSetupDialog(
                                                      context);
                                              if (setup == null ||
                                                  !context.mounted) {
                                                return;
                                              }
                                              controller
                                                  .configureOfflineSinglePlayer(
                                                difficulty: setup.difficulty,
                                                targetPieces: setup.targetScore,
                                                playerCount: setup.playerCount,
                                              );
                                              await Navigator.push(
                                                context,
                                                MaterialPageRoute(
                                                  builder: (_) =>
                                                      const GameScreen(),
                                                ),
                                              );
                                              if (mounted) setState(() {});
                                            },
                                            compact: compact,
                                          ),
                                          const SizedBox(height: 12),
                                          _menuButton(
                                            "LOCAL PLAY (2–4P)",
                                            () async {
                                              final setup =
                                                  await showLocalTwoPlayerSetupDialog(
                                                      context);
                                              if (setup == null ||
                                                  !context.mounted) {
                                                return;
                                              }
                                              if (setup.playerCount > 2 ||
                                                  setup.isBots.any((b) => b)) {
                                                controller.configureLocalParty(
                                                  names: setup.playerNames,
                                                  isBots: setup.isBots,
                                                  avatars: setup.avatars,
                                                  difficulty:
                                                      setup.aiDifficulty,
                                                  targetPieces:
                                                      setup.targetScore,
                                                  enableUndo: setup.allowUndo,
                                                );
                                              } else {
                                                controller
                                                    .configureLocalTwoPlayer(
                                                  player1Name: setup.p1Name,
                                                  player2Name: setup.p2Name,
                                                  targetPieces:
                                                      setup.targetScore,
                                                  enableUndo: setup.allowUndo,
                                                );
                                              }
                                              await Navigator.push(
                                                context,
                                                MaterialPageRoute(
                                                  builder: (_) =>
                                                      const GameScreen(),
                                                ),
                                              );
                                              if (mounted) setState(() {});
                                            },
                                            compact: compact,
                                          ),
                                          const SizedBox(height: 12),
                                          _menuButton(
                                            "ONLINE PLAY",
                                            () {
                                              showDialog(
                                                context: context,
                                                builder: (_) =>
                                                    MultiplayerHubDialog(
                                                  controller: controller,
                                                  onOpenGameScreen: () async {
                                                    await Navigator.push(
                                                      context,
                                                      MaterialPageRoute(
                                                        builder: (_) =>
                                                            const GameScreen(),
                                                      ),
                                                    );
                                                    if (mounted) {
                                                      setState(() {});
                                                    }
                                                  },
                                                  onOutdatedClient: (minVer) {
                                                    _showOutdatedClientDialog(
                                                      context,
                                                      minVer,
                                                    );
                                                  },
                                                ),
                                              );
                                            },
                                            badgeText: mm.waitingCount > 0
                                                ? "${mm.waitingCount} WAITING"
                                                : (mm.onlineCount > 0
                                                    ? "${mm.onlineCount} ONLINE"
                                                    : "FRIENDS"),
                                            badgeColor: mm.waitingCount > 0
                                                ? Colors.greenAccent
                                                : Colors.amberAccent,
                                            compact: compact,
                                          ),
                                          const SizedBox(height: 12),
                                          _menuButton(
                                            "BACK",
                                            () => setState(
                                                () => _isMenuShifted = false),
                                            isSecondary: true,
                                            compact: compact,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),

                              if (kIsWeb && !isStandaloneWebApp()) ...[
                                const SizedBox(height: 14),
                                _googlePlayPill(),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  static const String _kYutPlayStoreUrl =
      'https://play.google.com/store/apps/details?id=com.superjeffc.yut';

  Widget _googlePlayPill() {
    return Tooltip(
      message: 'Download Yut on Google Play',
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(22),
        clipBehavior: Clip.antiAlias,
        child: Ink(
          decoration: BoxDecoration(
            color: const Color(0xFF1F2B34).withValues(alpha: 0.88),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: const Color(0xFF34D399).withValues(alpha: 0.55),
            ),
          ),
          child: InkWell(
            onTap: () {
              SoundService.instance.play("tap");
              openExternalUrl(_kYutPlayStoreUrl);
            },
            borderRadius: BorderRadius.circular(22),
            splashColor: const Color(0xFF34D399).withValues(alpha: 0.2),
            hoverColor: const Color(0xFF34D399).withValues(alpha: 0.12),
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _GooglePlayMark(
                    size: 16,
                    color: Color(0xFF34D399),
                  ),
                  SizedBox(width: 8),
                  Text(
                    'Get it on Google Play',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.2,
                    ),
                  ),
                  SizedBox(width: 6),
                  Icon(
                    Icons.open_in_new_rounded,
                    color: Color(0xFF34D399),
                    size: 14,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _titleIconPill({
    required IconData icon,
    required bool active,
    required String tooltip,
    required VoidCallback onTap,
  }) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: const Color(0xFF1F2B34).withValues(alpha: 0.88),
            shape: BoxShape.circle,
            border: Border.all(
              color: active ? Colors.white30 : Colors.white12,
            ),
          ),
          child: Icon(
            icon,
            color: active ? Colors.white : Colors.white54,
            size: 20,
          ),
        ),
      ),
    );
  }

  Widget _menuButton(
    String text,
    VoidCallback onPressed, {
    bool isSecondary = false,
    double? fontSize,
    String? badgeText,
    Color badgeColor = Colors.amberAccent,
    bool compact = false,
  }) {
    final effectiveSize = fontSize ?? (compact ? 15.0 : 16.5);
    return Container(
      width: double.infinity,
      height: 50,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.22),
            blurRadius: 8,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ElevatedButton(
        style: ElevatedButton.styleFrom(
          backgroundColor:
              isSecondary ? const Color(0xFF455A64) : const Color(0xFF56AFC1),
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(26),
          ),
          textStyle: TextStyle(
            fontSize: effectiveSize,
            fontWeight: FontWeight.bold,
            letterSpacing: compact ? 0.6 : 1.0,
          ),
        ),
        onPressed: () {
          updateMusicPlayback();
          SoundService.instance.play("tap");
          onPressed();
        },
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(text, maxLines: 1),
              if (badgeText != null) ...[
                const SizedBox(width: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: badgeColor,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    badgeText,
                    style: const TextStyle(
                      color: Colors.black,
                      fontSize: 10,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.3,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  // ============================================================================
  // OPTIONS DIALOG (Music, SFX, 2x Speed, Account Linking, Share, Credits)
  // ============================================================================
  void _showOptionsDialog(BuildContext context) {
    final shop = Shop.instance;
    final controller = context.read<GameController>();

    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setStateDialog) {
            return AlertDialog(
              backgroundColor: const Color(0xFF2C3E50),
              insetPadding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              titlePadding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
              contentPadding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
              actionsPadding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
              ),
              title: const Text(
                "Options",
                style:
                    TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
              ),
              content: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: min(MediaQuery.of(context).size.width - 48, 380),
                ),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SwitchListTile(
                        dense: true,
                        visualDensity: const VisualDensity(vertical: -3),
                        contentPadding: EdgeInsets.zero,
                        activeThumbColor: Colors.cyan,
                        title: const Text("Background Music",
                            style: TextStyle(color: Colors.white)),
                        value: shop.getSoundEnabled(),
                        onChanged: (val) {
                          setStateDialog(() => shop.setSoundEnabled(val));
                          updateMusicPlayback();
                          setState(() {});
                        },
                      ),
                      SwitchListTile(
                        dense: true,
                        visualDensity: const VisualDensity(vertical: -3),
                        contentPadding: EdgeInsets.zero,
                        activeThumbColor: Colors.cyan,
                        title: const Text("Sound Effects (SFX)",
                            style: TextStyle(color: Colors.white)),
                        value: shop.getSfxEnabled(),
                        onChanged: (val) {
                          setStateDialog(() => shop.setSfxEnabled(val));
                          if (val) SoundService.instance.play("tap");
                          setState(() {});
                        },
                      ),
                      SwitchListTile(
                        dense: true,
                        visualDensity: const VisualDensity(vertical: -3),
                        contentPadding: EdgeInsets.zero,
                        activeThumbColor: Colors.cyan,
                        title: const Text("Voice Announcer",
                            style: TextStyle(color: Colors.white)),
                        value: shop.getVoiceEnabled(),
                        onChanged: (val) {
                          setStateDialog(() => shop.setVoiceEnabled(val));
                          if (val) {
                            SoundService.instance.playVoice("roll_yut");
                          } else {
                            SoundService.instance.stopVoice();
                          }
                          setState(() {});
                        },
                      ),
                      _buildVoiceLangSelector(
                        currentLang: shop.getVoiceLang(),
                        enabled: shop.getVoiceEnabled(),
                        compact: true,
                        onSelect: (lang) {
                          setStateDialog(() => shop.setVoiceLang(lang));
                          SoundService.instance.playVoice(
                            "roll_yut",
                            lang: lang,
                            ignoreToggle: true,
                          );
                          setState(() {});
                        },
                      ),
                      SwitchListTile(
                        dense: true,
                        visualDensity: const VisualDensity(vertical: -3),
                        contentPadding: EdgeInsets.zero,
                        activeThumbColor: Colors.amberAccent,
                        title: const Text("Fast Animations (2x)",
                            style: TextStyle(color: Colors.white)),
                        subtitle: const Text("Snappier rolls & AI moves",
                            style:
                                TextStyle(color: Colors.white60, fontSize: 11)),
                        value: controller.isFastMode,
                        onChanged: (val) {
                          setStateDialog(() => controller.setFastMode(val));
                        },
                      ),
                      const Divider(color: Colors.grey, height: 10),
                      ListTile(
                        dense: true,
                        visualDensity: const VisualDensity(vertical: -2),
                        contentPadding: EdgeInsets.zero,
                        leading:
                            const Icon(Icons.sync_rounded, color: Colors.cyan),
                        title: const Text(
                          "Sync Across Devices",
                          style: TextStyle(color: Colors.white),
                        ),
                        subtitle: Text(
                          shop.isSyncEnabled()
                              ? "Sync key active"
                              : "No account needed • use a sync key",
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: shop.isSyncEnabled()
                                ? Colors.greenAccent
                                : Colors.white60,
                            fontSize: 11.5,
                          ),
                        ),
                        onTap: () {
                          Navigator.pop(context);
                          _showSyncDevicesDialog(context);
                        },
                      ),
                      const Divider(color: Colors.grey, height: 10),
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.share, color: Colors.cyan),
                        title: const Text("Share App",
                          style: TextStyle(color: Colors.white)),
                      onTap: () async {
                        Navigator.pop(context);
                        await Clipboard.setData(
                          const ClipboardData(text: "https://yut.superjeffc.com"),
                        );
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                  "Link copied to clipboard! (https://yut.superjeffc.com)"),
                            ),
                          );
                        }
                      },
                    ),
                      if (kIsWeb && !isStandaloneWebApp())
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: const _GooglePlayMark(
                            size: 20,
                            color: Color(0xFF34D399),
                          ),
                          title: const Text(
                            "Get on Google Play",
                            style: TextStyle(color: Colors.white),
                          ),
                          subtitle: const Text(
                            "Install the Android app",
                            style: TextStyle(
                              color: Colors.white60,
                              fontSize: 11.5,
                            ),
                          ),
                          onTap: () {
                            Navigator.pop(context);
                            openExternalUrl(_kYutPlayStoreUrl);
                          },
                        ),
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.info, color: Colors.cyan),
                        title: const Text("Credits",
                            style: TextStyle(color: Colors.white)),
                        onTap: () {
                          Navigator.pop(context);
                          showDialog(
                            context: context,
                            builder: (context) => AlertDialog(
                              backgroundColor: const Color(0xFF2C3E50),
                              title: const Text(
                                "Credits",
                                style: TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              content: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    "Developer: Jeff Chan\nVersion: ${GameController.appVersion}\n",
                                    style: TextStyle(
                                        color: Colors.white, height: 1.4),
                                  ),
                                  InkWell(
                                    onTap: () {
                                      openExternalUrl('https://superjeffc.com/');
                                    },
                                    child: const Text(
                                      "Website: https://superjeffc.com/",
                                      style: TextStyle(
                                        color: Colors.cyan,
                                        decoration: TextDecoration.underline,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.pop(context),
                                  child: const Text("OK",
                                      style: TextStyle(color: Colors.white)),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text("CLOSE",
                      style: TextStyle(color: Colors.white)),
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _showSyncDevicesDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (_) => _SyncDevicesDialog(
        onProfileChanged: () {
          if (mounted) setState(() {});
        },
      ),
    );
  }
}

class _SyncDevicesDialog extends StatefulWidget {
  final VoidCallback onProfileChanged;
  const _SyncDevicesDialog({required this.onProfileChanged});

  @override
  State<_SyncDevicesDialog> createState() => _SyncDevicesDialogState();
}

class _SyncDevicesDialogState extends State<_SyncDevicesDialog> {
  final TextEditingController _tokenCtrl = TextEditingController();
  bool _isLoading = false;
  String _errorMessage = "";
  String _statusMessage = "";

  @override
  void dispose() {
    _tokenCtrl.dispose();
    super.dispose();
  }

  Future<void> _generateKey() async {
    setState(() {
      _isLoading = true;
      _errorMessage = "";
      _statusMessage = "";
    });
    try {
      await Shop.instance.createSyncKey();
      widget.onProfileChanged();
      if (mounted) {
        setState(() {
          _statusMessage =
              "Sync key created! Copy and enter it on your other devices.";
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = e.toString().replaceAll("Exception:", "").trim();
        });
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _linkKey() async {
    final raw = _tokenCtrl.text.trim();
    if (raw.isEmpty) {
      setState(() => _errorMessage = "Enter a sync key first.");
      return;
    }
    setState(() {
      _isLoading = true;
      _errorMessage = "";
      _statusMessage = "";
    });
    try {
      await Shop.instance.linkSyncKey(raw);
      _tokenCtrl.clear();
      widget.onProfileChanged();
      if (mounted) {
        setState(() {
          _statusMessage = "Device linked and progress merged!";
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = e.toString().replaceAll("Exception:", "").trim();
        });
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _syncNow() async {
    setState(() {
      _isLoading = true;
      _errorMessage = "";
      _statusMessage = "";
    });
    final ok = await Shop.instance.syncWithCloud();
    widget.onProfileChanged();
    if (mounted) {
      setState(() {
        _isLoading = false;
        if (ok) {
          _statusMessage = "Profile synced!";
        } else {
          _errorMessage = "Sync failed. Check your connection and try again.";
        }
      });
    }
  }

  void _confirmDeleteCloudCopy() {
    showDialog(
      context: context,
      builder: (confirmCtx) => AlertDialog(
        backgroundColor: const Color(0xFF2C3E50),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(
          children: [
            Icon(Icons.warning_amber_rounded,
                color: Colors.redAccent, size: 26),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                "Delete Cloud Copy?",
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 17,
                ),
              ),
            ),
          ],
        ),
        content: const Text(
          "This permanently deletes the synced copy for this key from our server. Your local progress on this device will be kept.",
          style: TextStyle(color: Colors.white70, fontSize: 13, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(confirmCtx),
            child: const Text("CANCEL", style: TextStyle(color: Colors.white70)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.redAccent,
              foregroundColor: Colors.white,
            ),
            onPressed: () async {
              Navigator.pop(confirmCtx);
              setState(() {
                _isLoading = true;
                _errorMessage = "";
                _statusMessage = "";
              });
              await Shop.instance.deleteCloudSyncCopy();
              widget.onProfileChanged();
              if (mounted) {
                setState(() {
                  _isLoading = false;
                  _statusMessage = "Cloud copy deleted.";
                });
              }
            },
            child: const Text("DELETE",
                style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final shop = Shop.instance;
    final syncToken = shop.getSyncToken();
    final screenWidth = MediaQuery.of(context).size.width;
    final screenHeight = MediaQuery.of(context).size.height;

    return AlertDialog(
      backgroundColor: const Color(0xFF243442),
      insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 20),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      titlePadding: const EdgeInsets.fromLTRB(18, 16, 16, 8),
      contentPadding: const EdgeInsets.fromLTRB(18, 8, 18, 8),
      title: const Row(
        children: [
          Icon(Icons.sync_rounded, color: Colors.cyanAccent, size: 22),
          SizedBox(width: 8),
          Expanded(
            child: Text(
              "Sync Across Devices",
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 17,
              ),
            ),
          ),
        ],
      ),
      content: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: min(screenWidth - 40, 400),
          maxHeight: screenHeight * 0.65,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (syncToken != null) ...[
                const Text(
                  "Your private anonymous sync key:",
                  style: TextStyle(color: Colors.white70, fontSize: 12.5),
                ),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF16212B),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: Colors.cyanAccent.withValues(alpha: 0.5),
                    ),
                  ),
                  child: Column(
                    children: [
                      SelectableText(
                        syncToken,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.cyanAccent,
                          fontFamily: 'monospace',
                          fontWeight: FontWeight.bold,
                          fontSize: 13.5,
                          letterSpacing: 0.8,
                        ),
                      ),
                      const SizedBox(height: 8),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF56AFC1),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 9),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(9),
                            ),
                          ),
                          icon: const Icon(Icons.copy, size: 16),
                          label: const Text(
                            "Copy Sync Key",
                            style: TextStyle(fontWeight: FontWeight.bold),
                          ),
                          onPressed: () async {
                            await Clipboard.setData(
                              ClipboardData(text: syncToken),
                            );
                            if (mounted) {
                              setState(() {
                                _statusMessage = "Sync key copied to clipboard!";
                                _errorMessage = "";
                              });
                            }
                          },
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                const Text(
                  "Enter this key on another phone or browser to sync coins, unlocked avatars, stats, and your leaderboard profile. Save it somewhere safe — since no email is stored, lost keys cannot be recovered.",
                  style: TextStyle(
                    color: Colors.white60,
                    fontSize: 11.5,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 12),
                if (_isLoading)
                  const Center(
                    child: Padding(
                      padding: EdgeInsets.symmetric(vertical: 8),
                      child:
                          CircularProgressIndicator(color: Colors.cyanAccent),
                    ),
                  )
                else
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.cyanAccent,
                          side: BorderSide(
                            color: Colors.cyanAccent.withValues(alpha: 0.5),
                          ),
                        ),
                        icon: const Icon(Icons.refresh, size: 16),
                        label: const Text("Sync Now"),
                        onPressed: _syncNow,
                      ),
                      TextButton(
                        onPressed: () {
                          shop.disconnectSyncLocal();
                          widget.onProfileChanged();
                          setState(() {
                            _statusMessage =
                                "Unlinked this device (cloud key remains active).";
                            _errorMessage = "";
                          });
                        },
                        child: const Text(
                          "Unlink Device",
                          style: TextStyle(color: Colors.orangeAccent),
                        ),
                      ),
                      TextButton(
                        onPressed: _confirmDeleteCloudCopy,
                        child: const Text(
                          "Delete Cloud Copy",
                          style: TextStyle(color: Colors.redAccent),
                        ),
                      ),
                    ],
                  ),
              ] else ...[
                const Text(
                  "Keep your coins, avatars, career stats, and leaderboard rank synced across devices with an anonymous key — no email or password needed.",
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 12.5,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF27AE60),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 11),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    icon: const Icon(Icons.vpn_key_rounded, size: 18),
                    label: const FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        "GENERATE SYNC KEY",
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                    onPressed: _isLoading ? null : _generateKey,
                  ),
                ),
                const SizedBox(height: 14),
                const Row(
                  children: [
                    Expanded(child: Divider(color: Colors.white24)),
                    Padding(
                      padding: EdgeInsets.symmetric(horizontal: 8),
                      child: Text(
                        "OR LINK EXISTING KEY",
                        style: TextStyle(
                          color: Colors.white54,
                          fontSize: 10.5,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    Expanded(child: Divider(color: Colors.white24)),
                  ],
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _tokenCtrl,
                  textCapitalization: TextCapitalization.characters,
                  style: const TextStyle(
                    color: Colors.white,
                    fontFamily: 'monospace',
                    fontSize: 12.5,
                    fontWeight: FontWeight.bold,
                  ),
                  decoration: InputDecoration(
                    hintText: "YUT-XXXX-XXXX-XXXX-XXXX",
                    hintStyle: const TextStyle(
                      color: Colors.white38,
                      fontSize: 12,
                    ),
                    filled: true,
                    fillColor: const Color(0xFF16212B),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide.none,
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                  ),
                  onSubmitted: (_) => _isLoading ? null : _linkKey(),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF56AFC1),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    onPressed: _isLoading ? null : _linkKey,
                    child: _isLoading
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Text(
                            "LINK THIS DEVICE",
                            style: TextStyle(fontWeight: FontWeight.bold),
                          ),
                  ),
                ),
              ],
              if (_errorMessage.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(
                  _errorMessage,
                  style: const TextStyle(color: Colors.redAccent, fontSize: 12),
                  textAlign: TextAlign.center,
                ),
              ],
              if (_statusMessage.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(
                  _statusMessage,
                  style:
                      const TextStyle(color: Colors.greenAccent, fontSize: 12),
                  textAlign: TextAlign.center,
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text("CLOSE", style: TextStyle(color: Colors.white)),
        ),
      ],
    );
  }
}

Widget _buildVoiceLangSelector({
  required String currentLang,
  required bool enabled,
  required ValueChanged<String> onSelect,
  bool compact = false,
}) {
  Widget langButton({
    required String code,
    required String label,
  }) {
    final bool selected = currentLang == code;
    return Expanded(
      child: InkWell(
        key: ValueKey('voice_lang_$code'),
        borderRadius: BorderRadius.circular(10),
        onTap: () => onSelect(code),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          padding: EdgeInsets.symmetric(
            horizontal: 8,
            vertical: compact ? 6 : 8,
          ),
          decoration: BoxDecoration(
            color: selected
                ? const Color(0xFF56AFC1).withValues(alpha: enabled ? 0.32 : 0.16)
                : const Color(0xFF1F2B34),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: selected
                  ? (enabled
                      ? Colors.cyanAccent
                      : Colors.cyanAccent.withValues(alpha: 0.45))
                  : Colors.white24,
              width: selected ? 1.5 : 1.0,
            ),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.volume_up_rounded,
                  size: 14,
                  color: selected ? Colors.cyanAccent : Colors.white54,
                ),
                const SizedBox(width: 5),
                Text(
                  label,
                  style: TextStyle(
                    color: selected ? Colors.white : Colors.white70,
                    fontSize: 12.5,
                    fontWeight: selected ? FontWeight.bold : FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  return Padding(
    padding: EdgeInsets.only(bottom: compact ? 4 : 6),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (!compact) ...[
          const Text(
            "Voice Pack (tap to preview)",
            style: TextStyle(color: Colors.white60, fontSize: 11.5),
          ),
          const SizedBox(height: 6),
        ],
        Row(
          children: [
            langButton(code: "ko", label: "한국어 Korean"),
            const SizedBox(width: 8),
            langButton(code: "en", label: "English"),
          ],
        ),
      ],
    ),
  );
}

class _RollGuideEntry {
  final int rollValue;
  final String clipId;
  final String label;
  final String stepBadge;
  final String oddsDetail;
  final Color accent;

  const _RollGuideEntry({
    required this.rollValue,
    required this.clipId,
    required this.label,
    required this.stepBadge,
    required this.oddsDetail,
    required this.accent,
  });
}

const List<_RollGuideEntry> _kRollGuideEntries = [
  _RollGuideEntry(
    rollValue: 1,
    clipId: 'roll_do',
    label: 'Do / 도',
    stepBadge: '+1',
    oddsDetail: '18.75%',
    accent: Color(0xFF56AFC1),
  ),
  _RollGuideEntry(
    rollValue: 2,
    clipId: 'roll_gae',
    label: 'Gae / 개',
    stepBadge: '+2',
    oddsDetail: '37.50%',
    accent: Color(0xFF3498DB),
  ),
  _RollGuideEntry(
    rollValue: 3,
    clipId: 'roll_geol',
    label: 'Geol / 걸',
    stepBadge: '+3',
    oddsDetail: '25.00%',
    accent: Color(0xFF2ECC71),
  ),
  _RollGuideEntry(
    rollValue: 4,
    clipId: 'roll_yut',
    label: 'Yut / 윷',
    stepBadge: '+4',
    oddsDetail: '6.25% • Bonus Roll',
    accent: Color(0xFFF1C40F),
  ),
  _RollGuideEntry(
    rollValue: 5,
    clipId: 'roll_mo',
    label: 'Mo / 모',
    stepBadge: '+5',
    oddsDetail: '6.25% • Bonus Roll',
    accent: Color(0xFFAB47BC),
  ),
  _RollGuideEntry(
    rollValue: -1,
    clipId: 'roll_backdo',
    label: 'Back Do / 빽도',
    stepBadge: '-1',
    oddsDetail: '6.25% • 1 step back',
    accent: Color(0xFFE67E22),
  ),
];

void _showHowToPlayDialog(BuildContext context) {
  showDialog(
    context: context,
    builder: (context) {
      int? lastPreviewedRoll;
      return StatefulBuilder(
        builder: (context, setDialogState) {
          return AlertDialog(
            backgroundColor: const Color(0xFF2C3E50),
            insetPadding:
                const EdgeInsets.symmetric(horizontal: 14, vertical: 20),
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
            title: const Text(
              "How To Play",
              style:
                  TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
            ),
            content: SizedBox(
              width: min(MediaQuery.of(context).size.width - 40, 440),
              height: min(480.0, MediaQuery.of(context).size.height * 0.65),
              child: Scrollbar(
                child: ListView(
                  padding: const EdgeInsets.only(right: 8),
                  children: [
                    Image.asset(
                      "assets/images/banner.png",
                      height: 95,
                      fit: BoxFit.contain,
                      errorBuilder: (_, _, _) => const SizedBox(),
                    ),
                    const SizedBox(height: 14),
                    const Text(
                      "OBJECTIVE\n\nBe the first player to move all of your pieces (4 in Standard, 3 in Blitz) around the board and cross home.\n\n"
                      "ROLL PHASE\n\nTap THROW to toss 4 wooden Yut sticks. Rolling Yut (+4), Mo (+5), or capturing an opponent grants a bonus roll! Tap the stick overlay anytime to speed through.\n",
                      style: TextStyle(
                          color: Colors.white, fontSize: 14, height: 1.45),
                    ),
                    const Text(
                      "MOVE PHASE & PRO TIPS\n\n"
                      "• Tap any jumping piece (or + New Piece) to see dotted path previews and tile badges (Capture, Stack, Shortcut, Finish).\n"
                      "• Tap a roll circle at the bottom to filter moves for that specific roll.\n"
                      "• Landing on orange corners or the center opens faster diagonal shortcuts!\n",
                      style: TextStyle(
                          color: Colors.white, fontSize: 14, height: 1.45),
                    ),
                    Image.asset(
                      "assets/images/yellow_tile_example.png",
                      height: 220,
                      fit: BoxFit.contain,
                      errorBuilder: (_, _, _) => const SizedBox(),
                    ),
                    const SizedBox(height: 14),
                    const Text(
                      "POSSIBLE ROLLS & ODDS",
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.4,
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Row(
                      children: [
                        Icon(
                          Icons.volume_up_rounded,
                          color: Colors.cyanAccent,
                          size: 14,
                        ),
                        SizedBox(width: 5),
                        Expanded(
                          child: Text(
                            "Tap any roll to hear Korean pronunciation",
                            style: TextStyle(
                              color: Colors.white70,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    for (final entry in _kRollGuideEntries)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Material(
                          color: lastPreviewedRoll == entry.rollValue
                              ? entry.accent.withValues(alpha: 0.22)
                              : const Color(0xFF1F2B34),
                          borderRadius: BorderRadius.circular(10),
                          child: InkWell(
                            key: ValueKey('rules_pronounce_${entry.clipId}'),
                            borderRadius: BorderRadius.circular(10),
                            onTap: () {
                              setDialogState(
                                () => lastPreviewedRoll = entry.rollValue,
                              );
                              SoundService.instance.playRollVoice(
                                entry.rollValue,
                                lang: 'ko',
                                ignoreToggle: true,
                              );
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: lastPreviewedRoll == entry.rollValue
                                      ? entry.accent
                                      : Colors.white12,
                                ),
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 34,
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 4,
                                    ),
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(
                                      color: entry.accent
                                          .withValues(alpha: 0.20),
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(
                                        color: entry.accent
                                            .withValues(alpha: 0.7),
                                      ),
                                    ),
                                    child: Text(
                                      entry.stepBadge,
                                      style: TextStyle(
                                        color: entry.accent,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          entry.label,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                        Text(
                                          entry.oddsDetail,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            color: Colors.white70,
                                            fontSize: 11.5,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Container(
                                    width: 28,
                                    height: 28,
                                    decoration: BoxDecoration(
                                      color: Colors.cyanAccent
                                          .withValues(alpha: 0.14),
                                      shape: BoxShape.circle,
                                    ),
                                    child: const Icon(
                                      Icons.volume_up_rounded,
                                      color: Colors.cyanAccent,
                                      size: 16,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    const SizedBox(height: 10),
                    const Text(
                      "COINS & QUESTS\n\n"
                      "• Online / Friend Win: 5 Coins (Loss: 2)\n"
                      "• Vs AI Win: Easy 2 / Normal 3 / Hard 5 Coins (Loss: 1)\n"
                      "• Complete Daily Quests in Stats & Quests for bonus coins!\n",
                      style: TextStyle(
                          color: Colors.white, fontSize: 14, height: 1.45),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text("GOT IT",
                    style: TextStyle(color: Colors.cyanAccent)),
              ),
            ],
          );
        },
      );
    },
  );
}

// ============================================================================
// GAME SCREEN (THE BOARD)
// ============================================================================
class GameScreen extends StatefulWidget {
  const GameScreen({super.key});

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> with WidgetsBindingObserver {
  WebSocketChannel? _gameChannel;
  Timer? _blinkTimer;
  Timer? _countdownTimer;
  Timer? _reconnectGraceTimer;
  Timer? _autoReconnectTimer;

  bool _isBlinking = false;
  bool _intentionalExit = false;
  int _reconnectAttempts = 0;
  bool _isReconnectingSelf = false;
  bool _isRefreshingAsync = false;

  GameController? _controllerRef;
  String _precachedAvatarsKey = "";

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final controller = Provider.of<GameController>(context, listen: false);
    if (_controllerRef != controller) {
      _controllerRef?.detachAnimationHost();
      _controllerRef = controller;
      controller.attachAnimationHost();
    }
    _precacheBoardSprites(controller.getActiveAvatars());
  }

  void _precacheBoardSprites(List<String> selectedAvatars) {
    final activeBg = Shop.instance.getSelectedBackground();
    final key = "${selectedAvatars.join("|")}|${activeBg.id}";
    if (key == _precachedAvatarsKey || !mounted) return;
    _precachedAvatarsKey = key;
    final shop = Shop.instance;
    final paths = <String>{
      activeBg.assetPath,
      "assets/images/finish1.png",
      "assets/images/finish2.png",
    };
    for (final animal in selectedAvatars) {
      paths.add(shop.getGoalImagePath(animal));
      for (int stack = 1; stack <= 4; stack++) {
        paths.addAll(shop.getJumpFrames(animal, stack));
      }
    }
    for (final path in paths) {
      precacheImage(AssetImage(path), context).catchError((_) {});
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    _blinkTimer = Timer.periodic(const Duration(milliseconds: 580), (_) {
      if (mounted && (_controllerRef?.highlightedTiles.isNotEmpty ?? false)) {
        setState(() => _isBlinking = !_isBlinking);
      }
    });

    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      final c = _controllerRef;
      if (c != null && c.isMultiplayer && c.turnDeadline != null && !c.isGameOver) {
        setState(() {});
      }
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final controller = Provider.of<GameController>(context, listen: false);
      _controllerRef = controller;

      if (controller.isMultiplayer) {
        _connectToGameRoom(controller);
      } else if (controller.isAsyncMatch) {
        controller.onSubmitAsyncTurn = (statePayload, summary) async {
          final updated = await Shop.instance.submitAsyncTurn(
            code: controller.asyncCode!,
            version: controller.asyncVersion,
            state: statePayload,
            summary: summary,
          );
          controller.asyncVersion =
              (updated["version"] as num?)?.toInt() ?? (controller.asyncVersion + 1);
          controller.asyncLastSummary =
              (updated["lastSummary"] ?? summary).toString();
        };
      }
    });
  }

  @override
  void dispose() {
    _intentionalExit = true;
    WidgetsBinding.instance.removeObserver(this);
    _blinkTimer?.cancel();
    _countdownTimer?.cancel();
    _reconnectGraceTimer?.cancel();
    _autoReconnectTimer?.cancel();
    _gameChannel?.sink.close();
    SoundService.instance.stopVoice();

    // Detach animation host & restore saved offline avatar selection
    final c = _controllerRef;
    c?.detachAnimationHost();
    if (c != null && (c.isMultiplayer || c.isAsyncMatch)) {
      Shop.instance.resetSelection();
    }
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden) {
      pauseBackgroundMusic();
      SoundService.instance.stopVoice();
    } else if (state == AppLifecycleState.resumed) {
      updateMusicPlayback();
    }
  }

  Map<int, Offset> _calculateTileOffsets(
    double width,
    double boardSize,
    double centerY,
  ) {
    double padding = boardSize / 50.0;
    double space = boardSize / 25.0;
    double tileSize = (boardSize - padding * 2 - space * 5) / 6;

    Map<int, Offset> offsets = {};

    // Tiles 0 to 5 (Right side going up)
    for (int i = 0; i < 6; i++) {
      double x = width / 2 + boardSize / 2 - tileSize - padding;
      double y = centerY + boardSize / 2 - i * (tileSize + space) - tileSize - padding;
      offsets[i] = Offset(x, y);
    }

    // Tiles 6 to 9 (Top side going left)
    for (int i = 6; i < 10; i++) {
      double x = offsets[5]!.dx - (i - 5) * (tileSize + space);
      double y = offsets[5]!.dy;
      offsets[i] = Offset(x, y);
    }

    // Tiles 10 to 15 (Left side going down)
    for (int i = 10; i < 16; i++) {
      double x = offsets[9]!.dx - tileSize - space;
      double y = offsets[5 - (i - 10)]!.dy;
      offsets[i] = Offset(x, y);
    }

    // Tiles 16 to 19 (Bottom side going right)
    for (int i = 16; i < 20; i++) {
      double x = offsets[9 - (i - 16)]!.dx;
      double y = offsets[15]!.dy;
      offsets[i] = Offset(x, y);
    }

    // Diagonal 20 to 24 (Top-Right corner to Bottom-Left corner, passing center 22)
    for (int i = 20; i < 25; i++) {
      double x = width / 2 -
          tileSize / 2 +
          (22 - i) * (offsets[0]!.dx - (width / 2 - tileSize / 2)) / 3;
      double y = centerY -
          tileSize / 2 -
          (22 - i) * (offsets[0]!.dy - (centerY - tileSize / 2)) / 3;
      offsets[i] = Offset(x, y);
    }

    // Diagonal 25 to 28 (Top-Left corner to Bottom-Right corner, skipping center 22)
    for (int i = 25; i < 29; i++) {
      int j = i;
      if (i > 26) j++;
      double x = width / 2 -
          tileSize / 2 +
          (j - 27) * (offsets[0]!.dx - (width / 2 - tileSize / 2)) / 3;
      double y = centerY -
          tileSize / 2 +
          (j - 27) * (offsets[0]!.dy - (centerY - tileSize / 2)) / 3;
      offsets[i] = Offset(x, y);
    }

    return offsets;
  }

  int _secondsRemaining(DateTime? deadline) {
    if (deadline == null) return 0;
    final diff = deadline.difference(DateTime.now()).inSeconds;
    return diff < 0 ? 0 : diff;
  }

  @override
  Widget build(BuildContext context) {
    final controller = Provider.of<GameController>(context);
    final shop = Shop.instance;

    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: () {
        updateMusicPlayback();
        if (!controller.isLocalHumanTurn) return;
        if (controller.selectedPieceIndex != null) {
          controller.cancelSelection();
        }
      },
      child: PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (didPop) return;
          _showQuitConfirmation(context, controller);
        },
        child: Scaffold(
          backgroundColor: const Color(0xFF1E262C),
          body: SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) {
                double width = constraints.maxWidth;
                double height = constraints.maxHeight;

                // Explicit non-overlapping vertical bands for mobile + desktop!
                final bool isMultiParty = controller.playerCount > 2;
                final bool useTwoRowPartyHud =
                    isMultiParty && width < 600 && height >= 480;
                final double topBarHeight = isMultiParty
                    ? (useTwoRowPartyHud
                        ? (height < 620 ? 74.0 : 84.0)
                        : (height < 480 ? 44.0 : 56.0))
                    : (width < 480 ? 54.0 : min(66.0, max(54.0, height * 0.085)));
                final bool hasTurnTimer = controller.isMultiplayer &&
                    controller.turnDeadline != null &&
                    !controller.waitingForOpponent &&
                    !controller.isGameOver;
                final double timerTop = topBarHeight + 3.0;
                final double timerHeight = hasTurnTimer ? 18.0 : 0.0;
                final double utilityTop = timerTop + timerHeight + 4.0;
                const double utilityHeight = 34.0;
                final double topReserve = utilityTop + utilityHeight + 14.0;

                // Bottom HUD bands: Roll slots (44) + Action button (50) + Status pill (58) + spacing
                final double bottomReserve = height < 620 ? 152.0 : 164.0;
                final double availableBoardHeight =
                    max(180.0, height - topReserve - bottomReserve);

                // Reserve dedicated space below the board whenever the Finish Gate
                // sits underneath Start tile 0 (portrait/tablet/square) so the Finish
                // art never overlaps the board or bottom HUD.
                final double tentativeBoardSize =
                    max(180.0, min(width - 20.0, availableBoardHeight));
                final double tentativeTileSize =
                    (tentativeBoardSize -
                            (tentativeBoardSize / 50.0) * 2 -
                            (tentativeBoardSize / 25.0) * 5) /
                        6.0;
                final double tentativeFinishW =
                    min(tentativeTileSize * 2.0, 108.0);
                final double tentativeRightGap =
                    (tentativeTileSize * 0.45).clamp(22.0, 40.0);
                final double tentativeRightMargin =
                    (width - tentativeBoardSize) / 2.0 +
                        (tentativeBoardSize / 50.0);
                final bool preferRightFinishGate =
                    availableBoardHeight < width - 20.0 &&
                        tentativeRightMargin >=
                            tentativeFinishW + tentativeRightGap + 10.0;

                double boardSize;
                double centerY;
                if (preferRightFinishGate) {
                  boardSize = tentativeBoardSize;
                  centerY = topReserve + availableBoardHeight / 2.0;
                } else {
                  final double finishBottomBand = height < 620 ? 52.0 : 64.0;
                  final double boardAvailableHeight =
                      max(168.0, availableBoardHeight - finishBottomBand);
                  boardSize =
                      max(168.0, min(width - 20.0, boardAvailableHeight));
                  centerY = topReserve + boardAvailableHeight / 2.0;
                }

                double padding = boardSize / 50.0;
                double tileSize =
                    (boardSize - padding * 2 - (boardSize / 25.0) * 5) / 6;

                final offsets =
                    _calculateTileOffsets(width, boardSize, centerY);
                final activeAvatars = controller.getActiveAvatars();
                final finishGateRect = calculateFinishGateRect(
                  tileOffsets: offsets,
                  tileSize: tileSize,
                  width: width,
                  height: height,
                  bottomReserve: bottomReserve,
                );

                bool isRollButtonVisible =
                    (controller.board.rollEmpty() ||
                            controller.tipsText == "Roll again!") &&
                        controller.isLocalHumanTurn &&
                        !controller.isRollInProgress &&
                        !controller.isMoveInProgress &&
                        !controller.isGameOver;

                final int secsLeft = _secondsRemaining(controller.turnDeadline);

                final activeBg = shop.getSelectedBackground();

                return SizedBox(
                  width: width,
                  height: height,
                  child: Stack(
                  children: [
                    // Background Board (Customizable Theme)
                    Positioned.fill(
                      child: GestureDetector(
                        onTap: () {
                          if (!controller.isLocalHumanTurn) return;
                          if (controller.selectedPieceIndex != null) {
                            controller.cancelSelection();
                          }
                        },
                        child: Image.asset(
                          activeBg.assetPath,
                          fit: BoxFit.cover,
                          gaplessPlayback: true,
                        ),
                      ),
                    ),

                    // Subtle Isolated Ambient Particles for Themed Boards
                    if (activeBg.particleStyle != BoardParticleStyle.none)
                      Positioned.fill(
                        child: AmbientBoardParticles(
                          style: activeBg.particleStyle,
                        ),
                      ),

                    // 1. Board Lines (theme-tinted for readability on both light & dark boards)
                    if (offsets.containsKey(10) &&
                        offsets.containsKey(0) &&
                        offsets.containsKey(15))
                      Positioned(
                        left: offsets[10]!.dx + tileSize / 2,
                        top: offsets[10]!.dy + tileSize / 2,
                        width: offsets[0]!.dx - offsets[10]!.dx,
                        height: offsets[15]!.dy - offsets[10]!.dy,
                        child: Opacity(
                          opacity: activeBg.lineOpacity,
                          child: Image.asset(
                            "assets/images/board_lines.png",
                            color: Color(activeBg.lineColorValue),
                            colorBlendMode: BlendMode.srcIn,
                            fit: BoxFit.fill,
                          ),
                        ),
                      ),

                    // 1b. Dotted Move Path Preview Overlay
                    if (controller.movePreviews.isNotEmpty)
                      Positioned.fill(
                        child: IgnorePointer(
                          child: CustomPaint(
                            painter: MovePathPreviewPainter(
                              tileOffsets: offsets,
                              previews: controller.movePreviews,
                              tileSize: tileSize,
                              finishTargetCenter: finishGateRect?.center,
                            ),
                          ),
                        ),
                      ),

                    // 2. Start Banner
                    if (offsets.containsKey(0))
                      Positioned(
                        left: offsets[0]!.dx + tileSize / 8,
                        top: offsets[0]!.dy + tileSize / 8,
                        width: 3.0 * tileSize / 4.0,
                        height: 3.0 * tileSize / 4.0,
                        child: Image.asset("assets/images/start_tile.png"),
                      ),

                    // 3. Arrow Overlays
                    ...[0, 5, 10, 22, 15].map((tileIdx) {
                      if (!offsets.containsKey(tileIdx)) {
                        return const SizedBox();
                      }
                      double rot = 0;
                      if (tileIdx == 0) rot = -pi / 2;
                      if (tileIdx == 5) rot = 135 * pi / 180;
                      if (tileIdx == 10 || tileIdx == 22) rot = 45 * pi / 180;

                      return Positioned(
                        left: offsets[tileIdx]!.dx + tileSize / 5,
                        top: offsets[tileIdx]!.dy + tileSize / 5,
                        width: 3.0 * tileSize / 5.0,
                        height: 3.0 * tileSize / 5.0,
                        child: Transform.rotate(
                          angle: rot,
                          child: Opacity(
                            opacity: activeBg.isDarkTheme ? 0.82 : 0.6,
                            child: Image.asset(
                              "assets/images/arrow.png",
                              color: activeBg.isDarkTheme
                                  ? const Color(0xFFE2F1FF)
                                  : null,
                              colorBlendMode: activeBg.isDarkTheme
                                  ? BlendMode.srcIn
                                  : null,
                            ),
                          ),
                        ),
                      );
                    }),

                    // 4. Tiles + Smart Move Preview Badges
                    ...offsets.keys.map((tileIdx) {
                      bool isSpecial = Board.specialTiles.contains(tileIdx);
                      bool isHighlighted =
                          controller.highlightedTiles.contains(tileIdx);
                      final preview = controller.movePreviews[tileIdx];

                      String tileAsset;
                      if (isHighlighted && _isBlinking) {
                        tileAsset = isSpecial
                            ? "assets/images/orange_marker2.png"
                            : "assets/images/blue_marker2.png";
                      } else {
                        tileAsset = isSpecial
                            ? "assets/images/orange_marker.png"
                            : "assets/images/blue_marker.png";
                      }

                      return Positioned(
                        left: offsets[tileIdx]!.dx,
                        top: offsets[tileIdx]!.dy,
                        width: tileSize,
                        height: tileSize,
                        child: GestureDetector(
                          onTap: () {
                            if (!controller.isLocalHumanTurn) return;
                            if (isHighlighted) {
                              controller.makeMove(tileIdx);
                            } else {
                              controller.cancelSelection();
                            }
                          },
                          child: Stack(
                            clipBehavior: Clip.none,
                            alignment: Alignment.center,
                            children: [
                              Image.asset(tileAsset, fit: BoxFit.contain),
                              if (isHighlighted && preview != null)
                                Positioned(
                                  top: -8,
                                  child: _buildTileBadge(preview),
                                ),
                            ],
                          ),
                        ),
                      );
                    }),

                    // 5. Finish Overlay Trigger (centered straight below Start tile 0, clamped above bottom HUD!)
                    if (controller.highlightedTiles.contains(32) &&
                        finishGateRect != null)
                      Positioned(
                        left: finishGateRect.left,
                        top: finishGateRect.top,
                        width: finishGateRect.width,
                        height: finishGateRect.height,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onTap: () {
                            if (!controller.isLocalHumanTurn) return;
                            controller.makeMove(32);
                          },
                          child: Stack(
                            clipBehavior: Clip.none,
                            alignment: Alignment.center,
                            children: [
                              Image.asset(
                                _isBlinking
                                    ? "assets/images/finish2.png"
                                    : "assets/images/finish1.png",
                                fit: BoxFit.contain,
                                gaplessPlayback: true,
                              ),
                              if (controller.movePreviews[32] != null)
                                Positioned(
                                  top: -5,
                                  child: _buildTileBadge(
                                      controller.movePreviews[32]!),
                                ),
                            ],
                          ),
                        ),
                      ),

                    // 6. Stationary Pieces on the Board (active moving piece is rendered at 60fps by PieceMoveOverlay)
                    ...() {
                      final activeMove = controller.activeMove;
                      final List<Map<String, int>> renderList = [];
                      for (int pIdx = 0; pIdx < controller.playerCount; pIdx++) {
                        if (controller.isPlayerEliminated(pIdx)) continue;
                        for (int pieceIdx = 0; pieceIdx < 4; pieceIdx++) {
                          renderList.add({'pIdx': pIdx, 'pieceIdx': pieceIdx});
                        }
                      }
                      renderList.sort((a, b) {
                        bool aActive =
                            (a['pIdx'] == controller.animatingPlayerIndex &&
                                    a['pieceIdx'] ==
                                        controller.animatingPieceIndex) ||
                                (a['pIdx'] == controller.turn &&
                                    a['pieceIdx'] ==
                                        controller.selectedPieceIndex);
                        bool bActive =
                            (b['pIdx'] == controller.animatingPlayerIndex &&
                                    b['pieceIdx'] ==
                                        controller.animatingPieceIndex) ||
                                (b['pIdx'] == controller.turn &&
                                    b['pieceIdx'] ==
                                        controller.selectedPieceIndex);
                        if (aActive && !bActive) return 1;
                        if (!aActive && bActive) return -1;
                        return 0;
                      });

                      return renderList.map((entry) {
                        final pIdx = entry['pIdx']!;
                        final pieceIdx = entry['pieceIdx']!;
                        final player = controller.players[pIdx];
                        final piece = player.pieces[pieceIdx];
                        final animal = activeAvatars[pIdx];
                        final seatColor =
                            kPlayerSeatColors[pIdx % kPlayerSeatColors.length];

                        if (piece.location == -1 || piece.location == 32) {
                          return const SizedBox();
                        }

                        // Hide piece currently animated smoothly by PieceMoveOverlay
                        if (activeMove != null &&
                            activeMove.playerIndex == pIdx &&
                            activeMove.pieceIndex == pieceIdx) {
                          return const SizedBox();
                        }

                        final offset = offsets[piece.location] ?? Offset.zero;
                        bool hasValidRollForPiece =
                            controller.board.getNonZeroRollCount() > 0;

                        bool isSelectable = controller.turn == pIdx &&
                            controller.isLocalHumanTurn &&
                            hasValidRollForPiece &&
                            !controller.isRollInProgress &&
                            !controller.isMoveInProgress &&
                            !isRollButtonVisible;

                        bool isSelected = controller.turn == pIdx &&
                            controller.selectedPieceIndex == pieceIdx;

                        return Positioned(
                          key: ValueKey("piece_${pIdx}_$pieceIdx"),
                          left: offset.dx + 2,
                          top: offset.dy + 2,
                          width: tileSize - 4,
                          height: tileSize - 4,
                          child: GestureDetector(
                            onTap: () {
                              if (!controller.isLocalHumanTurn) return;
                              if (isRollButtonVisible) return;
                              if (controller.highlightedTiles
                                  .contains(piece.location)) {
                                controller.makeMove(piece.location);
                              } else if (controller.turn == pIdx) {
                                if (controller.selectedPieceIndex == pieceIdx) {
                                  controller.cancelSelection();
                                } else {
                                  controller.selectPiece(pieceIdx);
                                }
                              }
                            },
                            child: Container(
                              decoration: isSelected
                                  ? BoxDecoration(
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color: Colors.yellowAccent,
                                        width: 2.5,
                                      ),
                                    )
                                  : (isMultiParty
                                      ? BoxDecoration(
                                          shape: BoxShape.circle,
                                          border: Border.all(
                                            color: seatColor.withValues(
                                              alpha: controller.turn == pIdx
                                                  ? 0.92
                                                  : 0.62,
                                            ),
                                            width: controller.turn == pIdx
                                                ? 2.0
                                                : 1.4,
                                          ),
                                          boxShadow: controller.turn == pIdx
                                              ? [
                                                  BoxShadow(
                                                    color: seatColor.withValues(
                                                        alpha: 0.35),
                                                    blurRadius: 6,
                                                  ),
                                                ]
                                              : null,
                                        )
                                      : null),
                              child: AnimatedPiece(
                                animal: animal,
                                stackValue: piece.value,
                                isSelectable: isSelectable,
                                size: tileSize - 4,
                              ),
                            ),
                          ),
                        );
                      }).toList();
                    }(),

                    // 6b. Non-blocking Tile Landing / Stack / Capture Ripple Burst
                    if (controller.activeLandingEffect != null &&
                        offsets.containsKey(
                            controller.activeLandingEffect!.tileIndex))
                      Positioned.fill(
                        child: LandingEffectOverlay(
                          key: ValueKey(
                              "landing_${controller.activeLandingEffect!.id}"),
                          effect: controller.activeLandingEffect!,
                          tileCenter: offsets[
                                  controller.activeLandingEffect!.tileIndex]! +
                              Offset(tileSize / 2.0, tileSize / 2.0),
                          tileSize: tileSize,
                        ),
                      ),

                    // 6c. 60fps Continuous Hop & Celebratory Finish Overlay
                    if (controller.activeMove != null)
                      Positioned.fill(
                        child: Builder(
                          builder: (_) {
                            final activeMove = controller.activeMove!;
                            return PieceMoveOverlay(
                              key: ValueKey("active_move_${activeMove.moveId}"),
                              move: activeMove,
                              animal: controller
                                  .getPlayerAvatar(activeMove.playerIndex),
                              tileOffsets: offsets,
                              tileSize: tileSize,
                              viewportWidth: width,
                              finishGateRect: finishGateRect,
                              onComplete: () => controller
                                  .completeActiveMoveAnimation(activeMove.moveId),
                            );
                          },
                        ),
                      ),

                    // 7. Top Player Stat Bars (Classic 2P bars OR Responsive 3–4P FFA Grid/Strip)
                    if (!isMultiParty)
                      Positioned(
                        left: 0,
                        top: 0,
                        width: width,
                        height: topBarHeight,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            // P1 Bar (Left)
                            Opacity(
                              opacity: controller.turn == 0 ? 1.0 : 0.52,
                              child: SizedBox(
                                width: width / 2.03,
                                height: topBarHeight,
                                child: Stack(
                                  children: [
                                    Positioned.fill(
                                      child: Image.asset(
                                        "assets/images/bar1.png",
                                        fit: BoxFit.fill,
                                      ),
                                    ),
                                    Positioned.fill(
                                      child: Padding(
                                        padding: EdgeInsets.only(
                                          left: width < 480 ? 8 : 12,
                                          right: width < 480 ? 16 : 20,
                                        ),
                                        child: _buildPlayerBarInner(
                                          isLeft: true,
                                          compact: width < 520,
                                          avatarAsset: shop.getIconImagePath(
                                              activeAvatars[0]),
                                          pieceAsset: shop.getImagePath(
                                              activeAvatars[0], 1),
                                          onAvatarTap: () =>
                                              showAnimalSplashPreviewDialog(
                                            context,
                                            animalId: activeAvatars[0],
                                            allowActions: false,
                                          ),
                                          name: controller.p1Name,
                                          score: controller.players[0].score,
                                          remaining: max(
                                            0,
                                            controller.targetScore -
                                                controller.players[0].numPieces,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            // P2 Bar (Right) — now identically vertically centered via Positioned.fill!
                            Opacity(
                              opacity: controller.turn == 1 ? 1.0 : 0.52,
                              child: SizedBox(
                                width: width / 2.03,
                                height: topBarHeight,
                                child: Stack(
                                  children: [
                                    Positioned.fill(
                                      child: Transform.flip(
                                        flipX: true,
                                        child: Image.asset(
                                          "assets/images/bar2.png",
                                          fit: BoxFit.fill,
                                        ),
                                      ),
                                    ),
                                    Positioned.fill(
                                      child: Padding(
                                        padding: EdgeInsets.only(
                                          left: width < 480 ? 16 : 20,
                                          right: width < 480 ? 8 : 12,
                                        ),
                                        child: _buildPlayerBarInner(
                                          isLeft: false,
                                          compact: width < 520,
                                          avatarAsset: shop.getIconImagePath(
                                              activeAvatars[1]),
                                          pieceAsset: shop.getImagePath(
                                              activeAvatars[1], 1),
                                          onAvatarTap: () =>
                                              showAnimalSplashPreviewDialog(
                                            context,
                                            animalId: activeAvatars[1],
                                            allowActions: false,
                                          ),
                                          name: controller.p2Name,
                                          score: controller.players[1].score,
                                          remaining: max(
                                            0,
                                            controller.targetScore -
                                                controller.players[1].numPieces,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      )
                    else
                      Positioned(
                        left: 6,
                        right: 6,
                        top: 2,
                        height: topBarHeight - 2,
                        child: _buildMultiPlayerTopHud(
                          context: context,
                          controller: controller,
                          activeAvatars: activeAvatars,
                          twoRowLayout: useTwoRowPartyHud,
                          compactHeight: height < 620,
                        ),
                      ),

                    // 7b. Online Turn Countdown Bar (dedicated band above utility bar — ZERO overlap!)
                    if (hasTurnTimer)
                      Positioned(
                        left: isMultiParty
                            ? 10
                            : (controller.turn == 0 ? 8 : width / 2 + 4),
                        top: timerTop,
                        width: isMultiParty ? width - 20 : width / 2 - 12,
                        height: timerHeight,
                        child: _buildTurnTimerBar(
                          secsLeft,
                          controller.turnDurationSec,
                          activeLabel: isMultiParty
                              ? (controller.turn == controller.myPlayerIndex
                                  ? "Your turn"
                                  : controller.getPlayerName(controller.turn))
                              : null,
                          accentColor: isMultiParty
                              ? kPlayerSeatColors[
                                  controller.turn % kPlayerSeatColors.length]
                              : null,
                        ),
                      ),

                    // 7c. Universal Mobile + Desktop In-Game Utility Bar (dedicated band!)
                    Positioned(
                      left: 10,
                      right: 10,
                      top: utilityTop,
                      height: utilityHeight,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          _miniActionButton(
                            icon: Icons.arrow_back,
                            tooltip: "Exit Match",
                            onTap: () => _showQuitConfirmation(context, controller),
                          ),
                          if (controller.canUndo) ...[
                            const SizedBox(width: 6),
                            _miniActionButton(
                              icon: Icons.undo,
                              label: "Undo",
                              tooltip: "Undo Last Move",
                              onTap: () => controller.undoLastMove(),
                            ),
                          ],
                          const Spacer(),
                          _miniActionButton(
                            icon: Icons.speed,
                            label: controller.isFastMode ? "2x" : "1x",
                            accent: controller.isFastMode
                                ? Colors.amberAccent
                                : Colors.white,
                            tooltip: "Toggle Animation Speed",
                            onTap: () {
                              SoundService.instance.play("tap");
                              controller.setFastMode(!controller.isFastMode);
                            },
                          ),
                          if (controller.isMultiplayer &&
                              !controller.waitingForOpponent &&
                              !controller.isGameOver) ...[
                            const SizedBox(width: 6),
                            _miniActionButton(
                              icon: Icons.emoji_emotions_outlined,
                              tooltip: "Send Reaction",
                              accent: Colors.amberAccent,
                              onTap: () {
                                showEmotePickerSheet(
                                  context,
                                  onSelect: (emoteId) {
                                    controller.onSendMultiplayerAction?.call({
                                      "type": "EMOTE",
                                      "emoteId": emoteId,
                                    });
                                  },
                                );
                              },
                            ),
                          ],
                          const SizedBox(width: 6),
                          _miniActionButton(
                            icon: Icons.tune,
                            tooltip: "Game Menu",
                            onTap: () => _showInGameMenuSheet(context, controller),
                          ),
                        ],
                      ),
                    ),

                    // 7d. Floating Emote Bubbles (safely positioned below utility bar)
                    if (!isMultiParty) ...[
                      if (controller.p1Emote != null)
                        Positioned(
                          left: 14,
                          top: utilityTop + utilityHeight + 6,
                          child: EmoteBubble(emoteId: controller.p1Emote!),
                        ),
                      if (controller.p2Emote != null)
                        Positioned(
                          right: 14,
                          top: utilityTop + utilityHeight + 6,
                          child: EmoteBubble(
                            emoteId: controller.p2Emote!,
                            alignRight: true,
                          ),
                        ),
                    ] else if (controller.playerEmotes.any((e) => e != null))
                      Positioned(
                        left: 10,
                        right: 10,
                        top: utilityTop + utilityHeight + 6,
                        child: IgnorePointer(
                          child: Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            alignment: WrapAlignment.center,
                            children: [
                              for (int p = 0; p < controller.playerCount; p++)
                                if (controller.getPlayerEmote(p) != null)
                                  FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        ConstrainedBox(
                                          constraints: const BoxConstraints(
                                              maxWidth: 92),
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 7,
                                              vertical: 4,
                                            ),
                                            decoration: BoxDecoration(
                                              color: kPlayerSeatColors[p %
                                                      kPlayerSeatColors.length]
                                                  .withValues(alpha: 0.92),
                                              borderRadius:
                                                  BorderRadius.circular(12),
                                            ),
                                            child: Text(
                                              controller.getPlayerName(p),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                color: Color(0xFF101921),
                                                fontSize: 10.5,
                                                fontWeight: FontWeight.w900,
                                              ),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 4),
                                        EmoteBubble(
                                          emoteId:
                                              controller.getPlayerEmote(p)!,
                                        ),
                                      ],
                                    ),
                                  ),
                            ],
                          ),
                        ),
                      ),

                    // 7e. Opponent Reconnecting / Self Reconnecting Grace Banner
                    if (controller.opponentReconnecting || _isReconnectingSelf)
                      Positioned(
                        top: utilityTop + utilityHeight + 6,
                        left: 14,
                        right: 14,
                        child: Center(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.orange.shade900
                                  .withValues(alpha: 0.94),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: Colors.amberAccent),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.amberAccent,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Flexible(
                                  child: Text(
                                    _isReconnectingSelf
                                        ? "Connection dropped — reconnecting..."
                                        : "${controller.reconnectingPlayerName ?? 'Opponent'} reconnecting... (${controller.reconnectSecondsLeft}s grace)",
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),

                    // 8. Clearer "+ New Piece" Trigger Button (auto-width — zero overflow!)
                    if (controller.players[controller.turn].numPieces <
                            controller.targetScore &&
                        controller.board.getPosRollCount() > 0 &&
                        !controller.board.rollEmpty() &&
                        controller.isLocalHumanTurn &&
                        !controller.isMoveInProgress &&
                        !isRollButtonVisible)
                      Positioned(
                        left: 12,
                        right: 12,
                        bottom: 52,
                        height: 46,
                        child: Center(
                          child: InkWell(
                            borderRadius: BorderRadius.circular(24),
                            onTap: () {
                              if (!controller.isLocalHumanTurn) return;
                              if (controller.selectedPieceIndex == -1) {
                                controller.cancelSelection();
                              } else {
                                controller.selectPiece(-1);
                              }
                            },
                            child: Container(
                              height: 44,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                              ),
                              decoration: BoxDecoration(
                                color: controller.selectedPieceIndex == -1
                                    ? const Color(0xFF56AFC1)
                                    : const Color(0xFF243442)
                                        .withValues(alpha: 0.94),
                                borderRadius: BorderRadius.circular(24),
                                border: Border.all(
                                  color: controller.selectedPieceIndex == -1
                                      ? Colors.yellowAccent
                                      : Colors.cyanAccent,
                                  width: 2,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.3),
                                    blurRadius: 6,
                                  ),
                                ],
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  AnimatedPiece(
                                    animal: activeAvatars[controller.turn],
                                    stackValue: 1,
                                    isSelectable: true,
                                    size: 30,
                                  ),
                                  const SizedBox(width: 6),
                                  const Text(
                                    "+ New",
                                    maxLines: 1,
                                    style: TextStyle(
                                      fontSize: 13,
                                      color: Colors.white,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),

                    // 9. Interactive Roll Slot Indicators (Tap to filter roll!)
                    Positioned(
                      left: 12,
                      bottom: 6,
                      width: width - 24,
                      height: 42,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: List.generate(5, (index) {
                          int roll = controller.board.rollArray[index];
                          String img = "assets/images/white_marker.png";
                          if (roll == -1) img = "assets/images/circleminus1.png";
                          if (roll == 1) img = "assets/images/circle1.png";
                          if (roll == 2) img = "assets/images/circle2.png";
                          if (roll == 3) img = "assets/images/circle3.png";
                          if (roll == 4) img = "assets/images/circle4.png";
                          if (roll == 5) img = "assets/images/circle5.png";

                          final bool isFiltered =
                              controller.selectedRollSlotIndex == index &&
                                  roll != 0;

                          return GestureDetector(
                            onTap: roll != 0
                                ? () => controller.toggleRollFilter(index)
                                : null,
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 140),
                              margin: const EdgeInsets.symmetric(horizontal: 4),
                              padding: const EdgeInsets.all(2),
                              width: isFiltered ? 40 : 36,
                              height: isFiltered ? 40 : 36,
                              decoration: isFiltered
                                  ? BoxDecoration(
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color: Colors.yellowAccent,
                                        width: 2.5,
                                      ),
                                      boxShadow: [
                                        BoxShadow(
                                          color: Colors.yellowAccent
                                              .withValues(alpha: 0.45),
                                          blurRadius: 8,
                                        ),
                                      ],
                                    )
                                  : null,
                              child: Image.asset(img),
                            ),
                          );
                        }),
                      ),
                    ),

                    // 10. High-Contrast Frosted Status & Tips Pill
                    Positioned(
                      left: 14,
                      right: 14,
                      bottom: height < 620 ? 100 : 106,
                      child: Center(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFF1A252F)
                                .withValues(alpha: 0.86),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.14),
                            ),
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                controller.statusText,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: width < 380 ? 14.5 : 16.5,
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                ),
                                textAlign: TextAlign.center,
                              ),
                              if (controller.tipsText.isNotEmpty) ...[
                                const SizedBox(height: 1),
                                Text(
                                  controller.tipsText,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: width < 380 ? 11.5 : 12.5,
                                    color: Colors.cyanAccent,
                                    fontWeight: FontWeight.w600,
                                  ),
                                  textAlign: TextAlign.center,
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),

                    // 11. Primary THROW Button
                    if (isRollButtonVisible)
                      Positioned(
                        left: width / 2 - 74,
                        bottom: 54,
                        width: 148,
                        height: 46,
                        child: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _throwButtonColor(controller.turn),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(26),
                              side: BorderSide(
                                color: _isBlinking
                                    ? Colors.yellow
                                    : Colors.transparent,
                                width: 3.2,
                              ),
                            ),
                          ),
                          onPressed: () {
                            if (!controller.isLocalHumanTurn) return;
                            controller.rollSticks();
                          },
                          child: const Text(
                            "THROW",
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 18,
                              color: Colors.white,
                              letterSpacing: 1.4,
                            ),
                          ),
                        ),
                      ),

                    // 11b. Async Match Waiting Action Bar (compact single-row, never overlaps status pill)
                    if (controller.isAsyncMatch &&
                        !controller.isGameOver &&
                        controller.turn != controller.myPlayerIndex)
                      Positioned(
                        left: 16,
                        right: 16,
                        bottom: 54,
                        height: 42,
                        child: Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 340),
                            child: Row(
                              children: [
                                Expanded(
                                  child: ElevatedButton.icon(
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: const Color(0xFF56AFC1),
                                      foregroundColor: Colors.white,
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 10, vertical: 8),
                                    ),
                                    icon: const Icon(Icons.copy, size: 15),
                                    label: const FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text("Share Link"),
                                    ),
                                    onPressed: () async {
                                      final link =
                                          "${getShareBaseUrl()}/?async=${controller.asyncCode}";
                                      await Clipboard.setData(
                                          ClipboardData(text: link));
                                      if (context.mounted) {
                                        ScaffoldMessenger.of(context)
                                            .showSnackBar(
                                          SnackBar(
                                            content: Text(
                                                "Copied link for ${controller.asyncCode}!"),
                                          ),
                                        );
                                      }
                                    },
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: OutlinedButton.icon(
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: Colors.white,
                                      backgroundColor: const Color(0xFF1A252F)
                                          .withValues(alpha: 0.75),
                                      side: const BorderSide(
                                          color: Colors.white38),
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 10, vertical: 8),
                                    ),
                                    icon: _isRefreshingAsync
                                        ? const SizedBox(
                                            width: 14,
                                            height: 14,
                                            child: CircularProgressIndicator(
                                                strokeWidth: 2),
                                          )
                                        : const Icon(Icons.refresh, size: 15),
                                    label: const FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text("Check Turn"),
                                    ),
                                    onPressed: _isRefreshingAsync
                                        ? null
                                        : () => _refreshAsyncState(controller),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),

                    // 12. Two-Stage Tactile Stick Roll Overlay (tap to skip!)
                    if (controller.isRollInProgress)
                      Positioned.fill(
                        child: SticksRollOverlay(
                          rollValue: controller.currentRollValue,
                          showResult: controller.showLandedSticks,
                          onTapSkip: () => controller.skipRollAnimation(),
                        ),
                      ),

                    // 12b. Private Friend Room Waiting Modal (2-4 Players)
                    if (controller.waitingForOpponent &&
                        controller.isPrivateRoom &&
                        !controller.isGameOver)
                      Positioned.fill(
                        child: Container(
                          color: Colors.black.withValues(alpha: 0.72),
                          child: Center(
                            child: SingleChildScrollView(
                              child: ConstrainedBox(
                                constraints:
                                    const BoxConstraints(maxWidth: 390),
                                child: Card(
                                  color: const Color(0xFF243442),
                                  margin: const EdgeInsets.all(16),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(20),
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.all(20),
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          controller.maxPlayers > 2
                                              ? Icons.groups
                                              : Icons.link,
                                          color: Colors.cyanAccent,
                                          size: 36,
                                        ),
                                        const SizedBox(height: 8),
                                        Text(
                                          controller.maxPlayers > 2
                                              ? "Waiting for Friends (${max(1, controller.waitingRoomPlayers.length)}/${controller.maxPlayers})..."
                                              : "Waiting for Friend...",
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 18.5,
                                            fontWeight: FontWeight.bold,
                                          ),
                                          textAlign: TextAlign.center,
                                        ),
                                        const SizedBox(height: 6),
                                        Text(
                                          controller.maxPlayers > 2
                                              ? "Share this room code or invite link so up to ${controller.maxPlayers} players can join:"
                                              : "Share this room code or invite link so your friend can join directly:",
                                          style: const TextStyle(
                                            color: Colors.white70,
                                            fontSize: 12.5,
                                          ),
                                          textAlign: TextAlign.center,
                                        ),
                                        if (controller.maxPlayers > 2) ...[
                                          const SizedBox(height: 12),
                                          _buildWaitingRoomRoster(controller),
                                        ],
                                        const SizedBox(height: 14),
                                        Container(
                                          width: double.infinity,
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 16,
                                            vertical: 10,
                                          ),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFF152028),
                                            borderRadius:
                                                BorderRadius.circular(14),
                                            border: Border.all(
                                              color: Colors.cyanAccent
                                                  .withValues(alpha: 0.7),
                                            ),
                                          ),
                                          child: Center(
                                            child: FittedBox(
                                              fit: BoxFit.scaleDown,
                                              child: SelectableText(
                                                controller.multiplayerRoomId ??
                                                    "",
                                                style: const TextStyle(
                                                  color: Colors.amberAccent,
                                                  fontSize: 26,
                                                  fontWeight: FontWeight.w900,
                                                  letterSpacing: 4,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(height: 14),
                                        Row(
                                          children: [
                                            Expanded(
                                              child: OutlinedButton.icon(
                                                style: OutlinedButton.styleFrom(
                                                  foregroundColor:
                                                      Colors.cyanAccent,
                                                  side: const BorderSide(
                                                      color: Colors.cyanAccent),
                                                  padding: const EdgeInsets
                                                      .symmetric(
                                                    horizontal: 8,
                                                    vertical: 10,
                                                  ),
                                                ),
                                                icon: const Icon(Icons.copy,
                                                    size: 15),
                                                label: const FittedBox(
                                                  fit: BoxFit.scaleDown,
                                                  child: Text("Copy Code"),
                                                ),
                                                onPressed: () async {
                                                  await Clipboard.setData(
                                                    ClipboardData(
                                                      text: controller
                                                              .multiplayerRoomId ??
                                                          "",
                                                    ),
                                                  );
                                                  if (context.mounted) {
                                                    ScaffoldMessenger.of(
                                                            context)
                                                        .showSnackBar(
                                                      const SnackBar(
                                                        content: Text(
                                                            "Room code copied!"),
                                                      ),
                                                    );
                                                  }
                                                },
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            Expanded(
                                              child: ElevatedButton.icon(
                                                style: ElevatedButton.styleFrom(
                                                  backgroundColor:
                                                      const Color(0xFF27AE60),
                                                  foregroundColor: Colors.white,
                                                  padding: const EdgeInsets
                                                      .symmetric(
                                                    horizontal: 8,
                                                    vertical: 10,
                                                  ),
                                                ),
                                                icon: const Icon(Icons.share,
                                                    size: 15),
                                                label: const FittedBox(
                                                  fit: BoxFit.scaleDown,
                                                  child: Text("Copy Link"),
                                                ),
                                                onPressed: () async {
                                                  final url =
                                                      "${getShareBaseUrl()}/?room=${controller.multiplayerRoomId}";
                                                  await Clipboard.setData(
                                                    ClipboardData(text: url),
                                                  );
                                                  if (context.mounted) {
                                                    ScaffoldMessenger.of(
                                                            context)
                                                        .showSnackBar(
                                                      SnackBar(
                                                        content: Text(
                                                            "Invite link copied! ($url)"),
                                                      ),
                                                    );
                                                  }
                                                },
                                              ),
                                            ),
                                          ],
                                        ),
                                        if (controller.canStartWaitingRoom) ...[
                                          const SizedBox(height: 10),
                                          SizedBox(
                                            width: double.infinity,
                                            child: ElevatedButton.icon(
                                              style: ElevatedButton.styleFrom(
                                                backgroundColor:
                                                    const Color(0xFF56AFC1),
                                                foregroundColor: Colors.white,
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  vertical: 11,
                                                ),
                                              ),
                                              icon: const Icon(Icons.play_arrow,
                                                  size: 20),
                                              label: Text(
                                                "START NOW (${controller.waitingRoomPlayers.length} PLAYERS)",
                                                style: const TextStyle(
                                                  fontWeight: FontWeight.bold,
                                                ),
                                              ),
                                              onPressed: () {
                                                SoundService.instance
                                                    .play("tap");
                                                controller
                                                    .onSendMultiplayerAction
                                                    ?.call({
                                                  "type": "START_MATCH",
                                                });
                                              },
                                            ),
                                          ),
                                        ] else if (controller.maxPlayers > 2 &&
                                            controller.myPlayerIndex !=
                                                controller.hostSeat) ...[
                                          const SizedBox(height: 10),
                                          const Text(
                                            "Auto-starts when full, or when the host starts early.",
                                            style: TextStyle(
                                              color: Colors.white60,
                                              fontSize: 11.5,
                                            ),
                                            textAlign: TextAlign.center,
                                          ),
                                        ],
                                        const SizedBox(height: 10),
                                        TextButton(
                                          onPressed: () {
                                            _intentionalExit = true;
                                            Navigator.pop(context);
                                          },
                                          child: Text(
                                            controller.myPlayerIndex ==
                                                    controller.hostSeat
                                                ? "Cancel Room"
                                                : "Leave Room",
                                            style: const TextStyle(
                                                color: Colors.redAccent),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),

                    // 13. Game Over Panel (With Online Rematch — responsive Wrap buttons!)
                    if (controller.isGameOver)
                      Positioned.fill(
                        child: Container(
                          color: Colors.black87,
                          child: Center(
                            child: SingleChildScrollView(
                              child: ConstrainedBox(
                                constraints:
                                    const BoxConstraints(maxWidth: 400),
                                child: Card(
                                  color: const Color(0xFF2C3E50),
                                  margin: const EdgeInsets.all(16),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(20),
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 22,
                                      vertical: 22,
                                    ),
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          controller.endedWithoutCompletion
                                              ? "MATCH ENDED"
                                              : "GAME OVER",
                                          style: const TextStyle(
                                            fontSize: 24,
                                            color: Colors.white,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                        const SizedBox(height: 12),
                                        Text(
                                          _gameOverHeadline(controller),
                                          style: const TextStyle(
                                            fontSize: 17,
                                            color: Colors.amber,
                                            fontWeight: FontWeight.w600,
                                          ),
                                          textAlign: TextAlign.center,
                                        ),
                                        if (isMultiParty &&
                                            !controller
                                                .endedWithoutCompletion) ...[
                                          const SizedBox(height: 12),
                                          _buildPartyStandings(
                                            controller,
                                            activeAvatars,
                                          ),
                                        ],
                                        if (!controller
                                                .endedWithoutCompletion &&
                                            (controller.lastAwardedCoins > 0 ||
                                                !controller.isAsyncMatch)) ...[
                                          const SizedBox(height: 12),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 14,
                                              vertical: 7,
                                            ),
                                            decoration: BoxDecoration(
                                              color: Colors.amber
                                                  .withValues(alpha: 0.15),
                                              borderRadius:
                                                  BorderRadius.circular(12),
                                              border: Border.all(
                                                color: Colors.amber
                                                    .withValues(alpha: 0.4),
                                              ),
                                            ),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Image.asset(
                                                  "assets/images/medal.png",
                                                  width: 20,
                                                  height: 20,
                                                  errorBuilder: (_, _, _) =>
                                                      const Icon(
                                                    Icons.monetization_on,
                                                    color: Colors.amber,
                                                    size: 20,
                                                  ),
                                                ),
                                                const SizedBox(width: 8),
                                                Flexible(
                                                  child: Text(
                                                    "+${controller.lastAwardedCoins > 0 ? controller.lastAwardedCoins : 1} Coins Earned!",
                                                    style: const TextStyle(
                                                      fontSize: 14,
                                                      color: Colors.amberAccent,
                                                      fontWeight:
                                                          FontWeight.bold,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                        if (controller.isMultiplayer &&
                                            controller
                                                .opponentRematchRequested &&
                                            !controller
                                                .myRematchRequested) ...[
                                          const SizedBox(height: 10),
                                          Text(
                                            isMultiParty
                                                ? "${controller.rematchRequestedSeats.length}/${controller.rematchNeededCount} players want a rematch!"
                                                : "Opponent wants a rematch!",
                                            style: const TextStyle(
                                              color: Colors.greenAccent,
                                              fontWeight: FontWeight.bold,
                                            ),
                                            textAlign: TextAlign.center,
                                          ),
                                        ],
                                        if (controller.isMultiplayer &&
                                            controller.myRematchRequested) ...[
                                          const SizedBox(height: 10),
                                          Text(
                                            isMultiParty
                                                ? "Waiting for others (${controller.rematchRequestedSeats.length}/${controller.rematchNeededCount} ready)..."
                                                : "Waiting for opponent to accept rematch...",
                                            style: const TextStyle(
                                              color: Colors.cyanAccent,
                                              fontSize: 12.5,
                                            ),
                                            textAlign: TextAlign.center,
                                          ),
                                        ],
                                        if (controller.isMultiplayer &&
                                            controller
                                                .opponentDeclinedRematch &&
                                            !isMultiParty) ...[
                                          const SizedBox(height: 10),
                                          const Text(
                                            "Opponent left the room.",
                                            style: TextStyle(
                                              color: Colors.white60,
                                              fontSize: 12.5,
                                            ),
                                            textAlign: TextAlign.center,
                                          ),
                                        ],
                                        const SizedBox(height: 20),
                                        Wrap(
                                          spacing: 10,
                                          runSpacing: 10,
                                          alignment: WrapAlignment.center,
                                          children: [
                                            if (!controller.isMultiplayer &&
                                                !controller.isAsyncMatch)
                                              ElevatedButton(
                                                style: ElevatedButton.styleFrom(
                                                  backgroundColor:
                                                      const Color(0xFF56AFC1),
                                                  foregroundColor: Colors.white,
                                                  padding: const EdgeInsets
                                                      .symmetric(
                                                    horizontal: 18,
                                                    vertical: 10,
                                                  ),
                                                ),
                                                onPressed: () {
                                                  controller.resetGame();
                                                },
                                                child: const Text(
                                                  "PLAY AGAIN",
                                                  style: TextStyle(
                                                      fontWeight:
                                                          FontWeight.bold),
                                                ),
                                              ),
                                            if (controller.isMultiplayer &&
                                                !controller
                                                    .endedWithoutCompletion &&
                                                (!controller
                                                        .opponentDeclinedRematch ||
                                                    isMultiParty))
                                              ElevatedButton.icon(
                                                style: ElevatedButton.styleFrom(
                                                  backgroundColor:
                                                      const Color(0xFF27AE60),
                                                  foregroundColor: Colors.white,
                                                  padding: const EdgeInsets
                                                      .symmetric(
                                                    horizontal: 14,
                                                    vertical: 10,
                                                  ),
                                                ),
                                                icon: const Icon(Icons.replay,
                                                    size: 17),
                                                label: Text(
                                                  controller.myRematchRequested
                                                      ? "REQUESTED"
                                                      : (controller
                                                              .opponentRematchRequested
                                                          ? "ACCEPT"
                                                          : "REMATCH"),
                                                  style: const TextStyle(
                                                      fontWeight:
                                                          FontWeight.bold),
                                                ),
                                                onPressed: controller
                                                        .myRematchRequested
                                                    ? null
                                                    : () {
                                                        controller
                                                            .setMyRematchRequested();
                                                        controller
                                                            .onSendMultiplayerAction
                                                            ?.call({
                                                          "type":
                                                              "REMATCH_REQUEST",
                                                        });
                                                      },
                                              ),
                                            ElevatedButton(
                                              style: ElevatedButton.styleFrom(
                                                backgroundColor:
                                                    const Color(0xFFE74C3C),
                                                foregroundColor: Colors.white,
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 20,
                                                  vertical: 10,
                                                ),
                                              ),
                                              onPressed: () {
                                                _intentionalExit = true;
                                                if (controller.isMultiplayer) {
                                                  controller
                                                      .onSendMultiplayerAction
                                                      ?.call({
                                                    "type": "REMATCH_DECLINE",
                                                  });
                                                }
                                                Navigator.pop(context);
                                              },
                                              child: const Text(
                                                "QUIT",
                                                style: TextStyle(
                                                    fontWeight:
                                                        FontWeight.bold),
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 16),
                                        Divider(
                                          color: Colors.white
                                              .withValues(alpha: 0.14),
                                          height: 1,
                                        ),
                                        const SizedBox(height: 12),
                                        const MoreGamesPromoSection(),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  String _gameOverHeadline(GameController controller) {
    if (controller.isMultiplayer || controller.isAsyncMatch) {
      if (controller.endedWithoutCompletion) {
        if (controller.statusText == "Match Ended (Timeout)") {
          return "Match ended due to turn timeout. No online win counted.";
        }
        if (controller.statusText == "Opponent Left") {
          return "Opponent left the match. No online win counted.";
        }
        return "Match ended early. No online win counted.";
      }
      int winIdx = controller.winnerIndex ?? -1;
      if (winIdx < 0 || winIdx >= controller.playerCount) {
        winIdx = controller.players
            .indexWhere((p) => p.hasWon(targetScore: controller.targetScore));
        if (winIdx < 0) winIdx = 0;
      }
      return winIdx == controller.myPlayerIndex
          ? "Congratulations, you won!"
          : "${controller.getPlayerName(winIdx)} wins!";
    }
    int winIdx = controller.winnerIndex ?? -1;
    if (winIdx < 0 || winIdx >= controller.playerCount) {
      winIdx = controller.players
          .indexWhere((p) => p.hasWon(targetScore: controller.targetScore));
      if (winIdx < 0) winIdx = 0;
    }
    if (controller.isSingleHumanVsAi) {
      return winIdx == 0
          ? "Congratulations, you won!"
          : "${controller.getPlayerName(winIdx)} wins!";
    }
    return "${controller.getPlayerName(winIdx)} Wins!";
  }

  Color _throwButtonColor(int turnIdx) {
    const colors = [
      Color(0xFF56AFC1), // P1 Cyan
      Color(0xFFE57C38), // P2 Orange
      Color(0xFF1F9D74), // P3 Emerald
      Color(0xFF8B5CF6), // P4 Purple
    ];
    return colors[turnIdx % colors.length];
  }

  Widget _buildMultiPlayerTopHud({
    required BuildContext context,
    required GameController controller,
    required List<String> activeAvatars,
    required bool twoRowLayout,
    required bool compactHeight,
  }) {
    Widget cardFor(int idx) {
      final shop = Shop.instance;
      final accent = kPlayerSeatColors[idx % kPlayerSeatColors.length];
      final bool isTurn = controller.turn == idx && !controller.isGameOver;
      final bool eliminated = controller.isPlayerEliminated(idx);
      final bool isBot = controller.isSeatBot(idx);
      final bool isMe =
          controller.isMultiplayer && idx == controller.myPlayerIndex;
      final int score = controller.players[idx].score;
      final int remaining = max(
        0,
        controller.targetScore - controller.players[idx].numPieces,
      );
      final double avatarSize = compactHeight ? 22.0 : 26.0;
      final double iconSize = compactHeight ? 10.5 : 12.0;

      return Expanded(
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 180),
          opacity: eliminated ? 0.36 : (isTurn ? 1.0 : 0.62),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: const Color(0xFF17222B).withValues(alpha: 0.90),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: isTurn ? accent : accent.withValues(alpha: 0.35),
                width: isTurn ? 2.0 : 1.0,
              ),
              boxShadow: isTurn
                  ? [
                      BoxShadow(
                        color: accent.withValues(alpha: 0.38),
                        blurRadius: 7,
                      ),
                    ]
                  : null,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                GestureDetector(
                  onTap: () => showAnimalSplashPreviewDialog(
                    context,
                    animalId: activeAvatars[idx],
                    allowActions: false,
                  ),
                  child: Image.asset(
                    shop.getIconImagePath(activeAvatars[idx]),
                    width: avatarSize,
                    height: avatarSize,
                    fit: BoxFit.contain,
                    errorBuilder: (_, _, _) => Icon(
                      Icons.pets,
                      color: accent,
                      size: avatarSize * 0.8,
                    ),
                  ),
                ),
                const SizedBox(width: 5),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 6,
                            height: 6,
                            margin: const EdgeInsets.only(right: 4),
                            decoration: BoxDecoration(
                              color: eliminated ? Colors.white38 : accent,
                              shape: BoxShape.circle,
                            ),
                          ),
                          Expanded(
                            child: Text(
                              isMe
                                  ? "${controller.getPlayerName(idx)} (You)"
                                  : controller.getPlayerName(idx),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: compactHeight ? 10.5 : 11.5,
                                fontWeight: FontWeight.bold,
                                height: 1.1,
                                decoration: eliminated
                                    ? TextDecoration.lineThrough
                                    : null,
                              ),
                            ),
                          ),
                          if (eliminated)
                            const Text(
                              "LEFT",
                              style: TextStyle(
                                color: Colors.redAccent,
                                fontSize: 8.5,
                                fontWeight: FontWeight.w900,
                              ),
                            )
                          else if (isBot)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 3.5,
                                vertical: 0.5,
                              ),
                              decoration: BoxDecoration(
                                color: accent.withValues(alpha: 0.22),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                "AI",
                                style: TextStyle(
                                  color: accent,
                                  fontSize: 8.5,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 1.5),
                      SizedBox(
                        height: iconSize + 1,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              ...List.generate(
                                score,
                                (_) => Icon(
                                  Icons.star,
                                  color: Colors.amber,
                                  size: iconSize,
                                ),
                              ),
                              ...List.generate(
                                remaining,
                                (_) => Padding(
                                  padding: const EdgeInsets.only(right: 1),
                                  child: Image.asset(
                                    shop.getImagePath(activeAvatars[idx], 1),
                                    width: iconSize,
                                    height: iconSize,
                                    fit: BoxFit.contain,
                                  ),
                                ),
                              ),
                              if (score == 0 && remaining == 0)
                                Text(
                                  "On board",
                                  style: TextStyle(
                                    color: accent.withValues(alpha: 0.85),
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    if (!twoRowLayout) {
      return Row(
        children: [
          for (int i = 0; i < controller.playerCount; i++) ...[
            if (i > 0) const SizedBox(width: 5),
            cardFor(i),
          ],
        ],
      );
    }

    return Column(
      children: [
        Expanded(
          child: Row(
            children: [
              cardFor(0),
              const SizedBox(width: 4),
              cardFor(1),
            ],
          ),
        ),
        const SizedBox(height: 4),
        Expanded(
          child: Row(
            children: [
              cardFor(2),
              if (controller.playerCount >= 4) ...[
                const SizedBox(width: 4),
                cardFor(3),
              ] else
                const Spacer(),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildWaitingRoomRoster(GameController controller) {
    final shop = Shop.instance;
    final joined = controller.waitingRoomPlayers;
    return Column(
      children: List.generate(controller.maxPlayers, (seatIdx) {
        final accent = kPlayerSeatColors[seatIdx % kPlayerSeatColors.length];
        Map<String, dynamic>? occupant;
        for (final entry in joined) {
          if ((entry["seat"] as num?)?.toInt() == seatIdx) {
            occupant = entry;
            break;
          }
        }
        final bool occupied = occupant != null;
        final String name = occupied
            ? (occupant["name"] ?? "Player ${seatIdx + 1}").toString()
            : "Open seat...";
        final String avatar = occupied
            ? (occupant["avatar"] ?? GameController.fallbackAvatars[seatIdx])
                .toString()
            : GameController.fallbackAvatars[seatIdx];
        final bool isMe = occupied && seatIdx == controller.myPlayerIndex;
        final bool isHost = occupied && seatIdx == controller.hostSeat;

        return Container(
          margin: const EdgeInsets.only(bottom: 6),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: occupied
                ? const Color(0xFF1A2833)
                : const Color(0xFF152028).withValues(alpha: 0.65),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: occupied
                  ? accent.withValues(alpha: 0.65)
                  : Colors.white12,
            ),
          ),
          child: Row(
            children: [
              if (occupied)
                Image.asset(
                  shop.getIconImagePath(avatar),
                  width: 22,
                  height: 22,
                  errorBuilder: (_, _, _) =>
                      Icon(Icons.pets, color: accent, size: 18),
                )
              else
                const Icon(Icons.person_outline,
                    color: Colors.white30, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  isMe ? "$name (You)" : name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: occupied ? Colors.white : Colors.white38,
                    fontSize: 12.5,
                    fontWeight: occupied ? FontWeight.bold : FontWeight.normal,
                  ),
                ),
              ),
              if (isHost)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.amberAccent.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: Colors.amberAccent.withValues(alpha: 0.6),
                    ),
                  ),
                  child: const Text(
                    "HOST",
                    style: TextStyle(
                      color: Colors.amberAccent,
                      fontSize: 9.5,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
            ],
          ),
        );
      }),
    );
  }

  Widget _buildPartyStandings(
    GameController controller,
    List<String> activeAvatars,
  ) {
    final shop = Shop.instance;
    final indices = List.generate(controller.playerCount, (i) => i);
    indices.sort((a, b) {
      if (a == controller.winnerIndex) return -1;
      if (b == controller.winnerIndex) return 1;
      final scoreCmp =
          controller.players[b].score.compareTo(controller.players[a].score);
      if (scoreCmp != 0) return scoreCmp;
      return a.compareTo(b);
    });

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFF1C2936),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white12),
      ),
      child: Column(
        children: indices.asMap().entries.map((entry) {
          final rank = entry.key + 1;
          final pIdx = entry.value;
          final accent = kPlayerSeatColors[pIdx % kPlayerSeatColors.length];
          final bool isWinner = pIdx == controller.winnerIndex;
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 2.5),
            child: Row(
              children: [
                SizedBox(
                  width: 22,
                  child: isWinner
                      ? const Icon(Icons.emoji_events,
                          color: Colors.amberAccent, size: 16)
                      : Text(
                          "#$rank",
                          style: const TextStyle(
                            color: Colors.white54,
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                ),
                Image.asset(
                  shop.getIconImagePath(activeAvatars[pIdx]),
                  width: 20,
                  height: 20,
                  errorBuilder: (_, _, _) =>
                      Icon(Icons.pets, color: accent, size: 16),
                ),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    controller.getPlayerName(pIdx),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: isWinner ? Colors.amberAccent : Colors.white,
                      fontSize: 12.5,
                      fontWeight:
                          isWinner ? FontWeight.bold : FontWeight.w500,
                    ),
                  ),
                ),
                Text(
                  "${controller.players[pIdx].score}/${controller.targetScore}",
                  style: TextStyle(
                    color: accent,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildPlayerBarInner({
    required bool isLeft,
    required bool compact,
    required String avatarAsset,
    required String pieceAsset,
    VoidCallback? onAvatarTap,
    required String name,
    required int score,
    required int remaining,
  }) {
    final avatarSize = compact ? 30.0 : 38.0;
    final starSize = compact ? 13.0 : 16.0;
    final pieceSize = compact ? 14.0 : 17.0;

    final avatarImage = Image.asset(
      avatarAsset,
      width: avatarSize,
      height: avatarSize,
      fit: BoxFit.contain,
      errorBuilder: (_, _, _) =>
          Icon(Icons.pets, color: Colors.white, size: avatarSize * 0.8),
    );
    final avatar = onAvatarTap == null
        ? avatarImage
        : Tooltip(
            message: "View splash art",
            child: GestureDetector(
              onTap: onAvatarTap,
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: avatarImage,
              ),
            ),
          );

    final scoreAndPieces = <Widget>[
      ...List.generate(
        score,
        (idx) => TweenAnimationBuilder<double>(
          key: ValueKey("score_star_${isLeft}_$idx"),
          tween: Tween<double>(begin: 0.25, end: 1.0),
          duration: const Duration(milliseconds: 360),
          curve: Curves.elasticOut,
          builder: (context, scale, child) => Transform.scale(
            scale: scale,
            child: child,
          ),
          child: Icon(Icons.star, color: Colors.amber, size: starSize),
        ),
      ),
      ...List.generate(
        remaining,
        (_) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 1),
          child: Image.asset(
            pieceAsset,
            width: pieceSize,
            height: pieceSize,
            fit: BoxFit.contain,
          ),
        ),
      ),
    ];

    if (compact) {
      // Clean 2-row layout on mobile: Name on top, Stars + Remaining pieces neatly below!
      final infoColumn = Expanded(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment:
              isLeft ? CrossAxisAlignment.start : CrossAxisAlignment.end,
          children: [
            Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 12,
                height: 1.15,
                shadows: [Shadow(color: Colors.black54, blurRadius: 2)],
              ),
            ),
            const SizedBox(height: 2),
            SizedBox(
              height: pieceSize,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment:
                    isLeft ? Alignment.centerLeft : Alignment.centerRight,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: isLeft
                      ? scoreAndPieces
                      : scoreAndPieces.reversed.toList(),
                ),
              ),
            ),
          ],
        ),
      );

      return Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: isLeft
            ? [avatar, const SizedBox(width: 6), infoColumn]
            : [infoColumn, const SizedBox(width: 6), avatar],
      );
    }

    // Spacious single-row layout on tablet/desktop
    final nameWidget = Flexible(
      child: Text(
        name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.bold,
          fontSize: 14,
          shadows: [Shadow(color: Colors.black54, blurRadius: 2)],
        ),
      ),
    );

    return Row(
      mainAxisAlignment:
          isLeft ? MainAxisAlignment.start : MainAxisAlignment.end,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: isLeft
          ? [
              avatar,
              const SizedBox(width: 8),
              nameWidget,
              const SizedBox(width: 8),
              ...scoreAndPieces,
            ]
          : [
              ...scoreAndPieces.reversed,
              const SizedBox(width: 8),
              nameWidget,
              const SizedBox(width: 8),
              avatar,
            ],
    );
  }

  Widget _buildTileBadge(MovePreviewInfo preview) {
    final String stepLabel =
        preview.rollUsed > 0 ? "+${preview.rollUsed}" : "-1";
    IconData? icon;
    String label = stepLabel;
    Color bg = const Color(0xFF1A2630);
    Color fg = Colors.white;

    if (preview.isFinish) {
      icon = Icons.flag;
      label = "GOAL";
      bg = const Color(0xFFF1C40F);
      fg = Colors.black;
    } else if (preview.willCapture) {
      icon = Icons.gps_fixed;
      bg = const Color(0xFFE74C3C);
    } else if (preview.willStack) {
      icon = Icons.layers;
      bg = const Color(0xFF2980B9);
    } else if (preview.isShortcut) {
      icon = Icons.turn_slight_right;
      bg = const Color(0xFF27AE60);
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4.5, vertical: 1.5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.white.withValues(alpha: 0.85), width: 1),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.45),
            blurRadius: 3,
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, color: fg, size: 10),
            const SizedBox(width: 2),
          ],
          Text(
            label,
            maxLines: 1,
            style: TextStyle(
              color: fg,
              fontSize: 9.5,
              height: 1.05,
              fontWeight: FontWeight.w900,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTurnTimerBar(
    int secsLeft,
    int totalSecs, {
    String? activeLabel,
    Color? accentColor,
  }) {
    final ratio = totalSecs > 0 ? (secsLeft / totalSecs).clamp(0.0, 1.0) : 0.0;
    final Color barColor = secsLeft <= 7
        ? Colors.redAccent
        : (secsLeft <= 15
            ? Colors.amberAccent
            : (accentColor ?? Colors.cyanAccent));

    return Row(
      children: [
        if (activeLabel != null) ...[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
            decoration: BoxDecoration(
              color: Colors.black54,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              activeLabel,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: accentColor ?? Colors.white,
                fontSize: 10,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          const SizedBox(width: 6),
        ],
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: ratio,
              minHeight: 5,
              backgroundColor: Colors.black38,
              valueColor: AlwaysStoppedAnimation(barColor),
            ),
          ),
        ),
        const SizedBox(width: 6),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
          decoration: BoxDecoration(
            color: Colors.black54,
            borderRadius: BorderRadius.circular(6),
          ),
          child: Text(
            "${secsLeft}s",
            style: TextStyle(
              color: barColor,
              fontSize: 10,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ],
    );
  }

  Widget _miniActionButton({
    required IconData icon,
    String? label,
    required String tooltip,
    Color accent = Colors.white,
    required VoidCallback onTap,
  }) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Container(
          height: 32,
          padding: EdgeInsets.symmetric(
            horizontal: label != null ? 9 : 8,
          ),
          decoration: BoxDecoration(
            color: const Color(0xFF1F2B34).withValues(alpha: 0.88),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.white24),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.28),
                blurRadius: 5,
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Icon(icon, color: accent, size: 17),
              if (label != null) ...[
                const SizedBox(width: 4),
                Text(
                  label,
                  style: TextStyle(
                    color: accent,
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  void _showInGameMenuSheet(BuildContext context, GameController controller) {
    final shop = Shop.instance;
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF22313F),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final ownedBgs = Shop.boardBackgrounds
                .where((bg) => shop.isBackgroundUnlocked(bg.id))
                .toList();
            final selectedBgId = shop.getSelectedBackgroundId();

            return SafeArea(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 18),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      "Game Menu",
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    SwitchListTile(
                      activeThumbColor: Colors.cyanAccent,
                      title: const Text("Background Music",
                          style: TextStyle(color: Colors.white)),
                      value: shop.getSoundEnabled(),
                      onChanged: (v) {
                        setSheetState(() => shop.setSoundEnabled(v));
                        updateMusicPlayback();
                      },
                    ),
                    SwitchListTile(
                      activeThumbColor: Colors.cyanAccent,
                      title: const Text("Sound Effects (SFX)",
                          style: TextStyle(color: Colors.white)),
                      value: shop.getSfxEnabled(),
                      onChanged: (v) {
                        setSheetState(() => shop.setSfxEnabled(v));
                        if (v) SoundService.instance.play("tap");
                      },
                    ),
                    SwitchListTile(
                      activeThumbColor: Colors.cyanAccent,
                      title: const Text("Voice Announcer",
                          style: TextStyle(color: Colors.white)),
                      value: shop.getVoiceEnabled(),
                      onChanged: (v) {
                        setSheetState(() => shop.setVoiceEnabled(v));
                        if (v) {
                          SoundService.instance.playVoice("roll_yut");
                        } else {
                          SoundService.instance.stopVoice();
                        }
                      },
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: _buildVoiceLangSelector(
                        currentLang: shop.getVoiceLang(),
                        enabled: shop.getVoiceEnabled(),
                        onSelect: (lang) {
                          setSheetState(() => shop.setVoiceLang(lang));
                          SoundService.instance.playVoice(
                            "roll_yut",
                            lang: lang,
                            ignoreToggle: true,
                          );
                        },
                      ),
                    ),
                    SwitchListTile(
                      activeThumbColor: Colors.amberAccent,
                      title: const Text("Fast Speed (2x)",
                          style: TextStyle(color: Colors.white)),
                      value: controller.isFastMode,
                      onChanged: (v) {
                        setSheetState(() => controller.setFastMode(v));
                      },
                    ),
                    if (ownedBgs.length > 1) ...[
                      const Divider(color: Colors.white12),
                      const Align(
                        alignment: Alignment.centerLeft,
                        child: Padding(
                          padding: EdgeInsets.fromLTRB(12, 4, 12, 8),
                          child: Text(
                            "BOARD THEME",
                            style: TextStyle(
                              color: Colors.white60,
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.9,
                            ),
                          ),
                        ),
                      ),
                      SizedBox(
                        height: 66,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          itemCount: ownedBgs.length,
                          separatorBuilder: (_, _) => const SizedBox(width: 8),
                          itemBuilder: (_, idx) {
                            final bg = ownedBgs[idx];
                            final isSelected = bg.id == selectedBgId;
                            return InkWell(
                              borderRadius: BorderRadius.circular(10),
                              onTap: () {
                                shop.selectBackground(bg.id);
                                SoundService.instance.play("tap");
                                setSheetState(() {});
                                if (mounted) setState(() {});
                              },
                              child: Container(
                                width: 88,
                                padding: const EdgeInsets.all(4),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF1A252F),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: isSelected
                                        ? Colors.cyanAccent
                                        : Colors.white24,
                                    width: isSelected ? 2 : 1,
                                  ),
                                ),
                                child: Column(
                                  children: [
                                    Expanded(
                                      child: ClipRRect(
                                        borderRadius: BorderRadius.circular(6),
                                        child: Image.asset(
                                          bg.assetPath,
                                          width: double.infinity,
                                          fit: BoxFit.cover,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      bg.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: isSelected
                                            ? Colors.cyanAccent
                                            : Colors.white70,
                                        fontSize: 9.5,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                      const SizedBox(height: 4),
                    ],
                    const Divider(color: Colors.white12),
                    ListTile(
                      leading: const Icon(Icons.help_outline,
                          color: Colors.cyanAccent),
                      title: const Text("How To Play / Rules",
                          style: TextStyle(color: Colors.white)),
                      onTap: () {
                        Navigator.pop(ctx);
                        _showHowToPlayDialog(context);
                      },
                    ),
                    ListTile(
                      leading: const Icon(Icons.exit_to_app,
                          color: Colors.redAccent),
                      title: const Text("Leave Match",
                          style: TextStyle(color: Colors.redAccent)),
                      onTap: () {
                        Navigator.pop(ctx);
                        _showQuitConfirmation(context, controller);
                      },
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _refreshAsyncState(GameController controller) async {
    if (controller.asyncCode == null) return;
    setState(() => _isRefreshingAsync = true);
    try {
      final game = await Shop.instance.getAsyncGame(controller.asyncCode!);
      if (mounted) {
        controller.configureAsyncMatch(game);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Refresh failed: $e")),
        );
      }
    } finally {
      if (mounted) setState(() => _isRefreshingAsync = false);
    }
  }

  // ============================================================================
  // MULTIPLAYER WEBSOCKET WITH RECONNECT, TIMERS, EMOTES, REMATCH, LAST_MOVE
  // ============================================================================
  void _connectToGameRoom(GameController controller) {
    final shop = Shop.instance;
    final playerId = Uri.encodeComponent(shop.getPlayerId());
    final name = Uri.encodeComponent(shop.getDisplayName());
    final selectedAnimals = shop.getSelectedAnimals();
    final avatar = Uri.encodeComponent(
      selectedAnimals.isNotEmpty ? selectedAnimals[0] : "Seal",
    );
    final room = Uri.encodeComponent(controller.multiplayerRoomId ?? "");
    final mode = controller.isPrivateRoom ? "private" : "quick";
    final pIndexParam =
        controller.myPlayerIndex < 0 ? "auto" : "${controller.myPlayerIndex}";

    final wsUrl = getWsUrl(
      "/api/ws/game?room=$room&playerIndex=$pIndexParam&playerId=$playerId&name=$name&avatar=$avatar&mode=$mode&targetScore=${controller.targetScore}&maxPlayers=${controller.maxPlayers}&clientVersion=${GameController.appVersion}",
    );

    try {
      _gameChannel?.sink.close();
      _gameChannel = WebSocketChannel.connect(Uri.parse(wsUrl));

      controller.onSendMultiplayerAction = (action) {
        try {
          _gameChannel?.sink.add(jsonEncode(action));
        } catch (_) {}
      };

      _gameChannel!.stream.listen(
        (event) async {
          if (!mounted) return;
          final data = jsonDecode(event.toString()) as Map<String, dynamic>;
          final type = data["type"];

          if (type == "outdated_client") {
            _showOutdatedClientDialog(
              context,
              (data["minVersion"] ?? GameController.appVersion).toString(),
            );
            return;
          }

          if (type == "room_full") {
            _intentionalExit = true;
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text("This private room is already full.")),
            );
            Navigator.pop(context);
            return;
          }

          if (type == "ping") {
            try {
              _gameChannel?.sink.add(jsonEncode({"type": "pong"}));
            } catch (_) {}
            return;
          }

          if (type == "waiting_for_opponent") {
            _reconnectAttempts = 0;
            if (_isReconnectingSelf) {
              setState(() => _isReconnectingSelf = false);
            }
            final rawLobbyPlayers = data["players"] as List?;
            final lobbyPlayers = rawLobbyPlayers
                ?.whereType<Map>()
                .map((m) => Map<String, dynamic>.from(m))
                .toList();
            controller.setWaitingForOpponentState(
              assignedIndex: (data["assignedIndex"] as num?)?.toInt(),
              roomMaxPlayers: (data["maxPlayers"] as num?)?.toInt(),
              hostSeatIndex: (data["hostSeat"] as num?)?.toInt(),
              playersList: lobbyPlayers,
            );
            return;
          }

          if (type == "init") {
            _reconnectAttempts = 0;
            if (_isReconnectingSelf) {
              setState(() => _isReconnectingSelf = false);
            }
            final players = (data["players"] as List?) ?? const [];
            controller.applyOnlinePlayers(
              players,
              assignedIndex: (data["assignedIndex"] as num?)?.toInt(),
              roomMaxPlayers: (data["maxPlayers"] as num?)?.toInt(),
            );
            _precacheBoardSprites(controller.getActiveAvatars());
            controller.waitingForOpponent = false;
            controller.setReconnectStatus(false, 0);
            controller.syncMultiplayerState(
              data["state"] as Map<String, dynamic>,
            );
            return;
          }

          if (type == "state") {
            final newState = data["state"] as Map<String, dynamic>;
            _handleMultiplayerStateUpdate(controller, newState);
            return;
          }

          if (type == "emote") {
            final pIdx = (data["playerIndex"] as num?)?.toInt() ?? 0;
            final emoteId = (data["emoteId"] ?? "").toString();
            controller.showEmote(pIdx, emoteId);
            return;
          }

          if (type == "player_eliminated") {
            _reconnectGraceTimer?.cancel();
            controller.setReconnectStatus(false, 0);
            final pIdx = (data["playerIndex"] as num?)?.toInt() ?? 0;
            final pName = (data["playerName"] ??
                    controller.getPlayerName(pIdx))
                .toString();
            final reason = (data["reason"] ?? "").toString();
            final msg = reason == "timeout"
                ? "$pName timed out twice and was removed — match continues!"
                : "$pName left the match — game continues!";
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(msg)),
            );
            if (data["state"] is Map<String, dynamic>) {
              controller.syncMultiplayerState(
                data["state"] as Map<String, dynamic>,
              );
            }
            return;
          }

          if (type == "turn_timeout") {
            final pIdx = (data["playerIndex"] as num?)?.toInt() ?? 0;
            final pName = (data["playerName"] ??
                    controller.getPlayerName(pIdx))
                .toString();
            final who = pIdx == controller.myPlayerIndex
                ? "Your turn timed out!"
                : (controller.playerCount > 2
                    ? "$pName's turn timed out!"
                    : "Opponent's turn timed out!");
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text("$who Turn passed.")),
            );
            controller.syncMultiplayerState(
              data["state"] as Map<String, dynamic>,
            );
            return;
          }

          if (type == "turn_timeout_forfeit") {
            final pIdx = (data["playerIndex"] as num?)?.toInt() ?? 0;
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  pIdx == controller.myPlayerIndex
                      ? "You timed out twice. Match ended without a result."
                      : "Opponent timed out twice. Match ended (no online win counted).",
                ),
              ),
            );
            controller.syncMultiplayerState(
              data["state"] as Map<String, dynamic>,
            );
            return;
          }

          if (type == "opponent_reconnecting") {
            final grace = (data["graceSeconds"] as num?)?.toInt() ?? 25;
            final rawName = data["playerName"]?.toString();
            final displayWho = controller.playerCount > 2 &&
                    rawName != null &&
                    rawName.isNotEmpty
                ? rawName
                : null;
            controller.setReconnectStatus(true, grace, playerName: displayWho);
            _reconnectGraceTimer?.cancel();
            _reconnectGraceTimer =
                Timer.periodic(const Duration(seconds: 1), (t) {
              if (!mounted || !controller.opponentReconnecting) {
                t.cancel();
                return;
              }
              final next = max(0, controller.reconnectSecondsLeft - 1);
              controller.setReconnectStatus(
                true,
                next,
                playerName: controller.reconnectingPlayerName,
              );
            });
            return;
          }

          if (type == "opponent_reconnected") {
            _reconnectGraceTimer?.cancel();
            controller.setReconnectStatus(false, 0);
            final rawName = data["playerName"]?.toString();
            final who = controller.playerCount > 2 &&
                    rawName != null &&
                    rawName.isNotEmpty
                ? rawName
                : "Opponent";
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text("$who reconnected!"),
                duration: const Duration(seconds: 2),
              ),
            );
            if (data["state"] != null) {
              controller.syncMultiplayerState(
                data["state"] as Map<String, dynamic>,
              );
            }
            return;
          }

          if (type == "rematch_requested") {
            final pIdx = (data["playerIndex"] as num?)?.toInt() ?? -1;
            final rawReady = data["readySeats"] as List?;
            final readySet = rawReady
                ?.map((e) => (e as num).toInt())
                .toSet();
            final needed = (data["neededCount"] as num?)?.toInt();
            controller.setOpponentRematchRequested(
              playerIndex: pIdx >= 0 ? pIdx : null,
              readySeats: readySet,
              neededCount: needed,
            );
            if (pIdx != controller.myPlayerIndex) {
              SoundService.instance.play("match");
            }
            return;
          }

          if (type == "rematch_declined" || type == "opponent_left") {
            controller.setOpponentDeclinedRematch();
            return;
          }

          if (type == "rematch_started") {
            final st = data["state"] as Map<String, dynamic>;
            final startTurn = (st["turn"] as num?)?.toInt() ?? 0;
            final players = data["players"] as List?;
            if (players != null && players.isNotEmpty) {
              controller.applyOnlinePlayers(
                players,
                assignedIndex: (data["assignedIndex"] as num?)?.toInt(),
                roomMaxPlayers: (data["maxPlayers"] as num?)?.toInt(),
              );
              _precacheBoardSprites(controller.getActiveAvatars());
            }
            controller.resetGame(startingTurn: startTurn);
            controller.syncMultiplayerState(st);
            SoundService.instance.play("bonus", haptic: true);
            return;
          }

          if (type == "opponent_disconnected") {
            _reconnectGraceTimer?.cancel();
            if (!controller.isGameOver) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text(
                      "Opponent left the match. No online win counted."),
                ),
              );
              controller.handleOpponentLeft();
            }
            return;
          }
        },
        onDone: () => _maybeAutoReconnect(controller),
        onError: (_) => _maybeAutoReconnect(controller),
      );
    } catch (_) {
      _maybeAutoReconnect(controller);
    }
  }

  void _maybeAutoReconnect(GameController controller) {
    if (!mounted || _intentionalExit || controller.isGameOver) return;
    if (_reconnectAttempts >= 4) {
      setState(() => _isReconnectingSelf = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Lost connection to game room.")),
      );
      return;
    }

    _reconnectAttempts++;
    setState(() => _isReconnectingSelf = true);
    _autoReconnectTimer?.cancel();
    _autoReconnectTimer = Timer(
      Duration(seconds: min(5, _reconnectAttempts * 2)),
      () {
        if (mounted && !_intentionalExit && !controller.isGameOver) {
          _connectToGameRoom(controller);
        }
      },
    );
  }

  bool _isProcessingState = false;
  final List<Map<String, dynamic>> _stateQueue = [];

  void _handleMultiplayerStateUpdate(
    GameController controller,
    Map<String, dynamic> newState,
  ) async {
    _stateQueue.add(newState);
    if (_isProcessingState) return;
    _isProcessingState = true;

    while (_stateQueue.isNotEmpty && mounted) {
      final stateToProcess = _stateQueue.removeAt(0);
      final activeTurn = controller.turn;
      final oldRollsLength = controller.board.rollIndex;
      final newRolls = (stateToProcess["rollsLeft"] as List?) ?? [];
      final lastMove = stateToProcess["lastMove"] as Map<String, dynamic>?;

      // 1. If another player rolled sticks, animate their roll + landed reveal
      if (activeTurn != controller.myPlayerIndex &&
          newRolls.length > oldRollsLength &&
          lastMove == null) {
        final newRollVal = controller.getRollValue(newRolls.last.toString());
        controller.setOpponentRollVisual(
          inProgress: true,
          showResult: false,
          rollValue: newRollVal,
          status: "${controller.getPlayerName(activeTurn)} is throwing...",
        );
        SoundService.instance.play("throw");

        await Future.delayed(
          Duration(milliseconds: controller.isFastMode ? 320 : 580),
        );
        if (!mounted) break;
        controller.setOpponentRollVisual(
          inProgress: true,
          showResult: true,
        );
        SoundService.instance.play(
          (newRollVal == 4 || newRollVal == 5)
              ? "bonus"
              : (newRollVal == -1 ? "backdo" : "land"),
        );

        await Future.delayed(
          Duration(milliseconds: controller.isFastMode ? 280 : 500),
        );
        if (!mounted) break;
        controller.setOpponentRollVisual(
          inProgress: false,
          showResult: false,
        );
      }

      // 2. If another player moved a piece, animate along the exact server-reported lastMove path!
      final movePlayer = (lastMove?["playerIndex"] as num?)?.toInt();
      if (lastMove != null &&
          movePlayer != null &&
          movePlayer != controller.myPlayerIndex) {
        await controller.animateOpponentMoveFromState(stateToProcess);
        if (!mounted) break;
      }

      // 3. Synchronize authoritative state
      controller.syncMultiplayerState(stateToProcess);
    }

    _isProcessingState = false;
  }

  void _showQuitConfirmation(BuildContext context, GameController controller) {
    final isOnlineActive =
        controller.isMultiplayer && !controller.isGameOver && !controller.waitingForOpponent;

    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          backgroundColor: const Color(0xFF2C3E50),
          title: const Text("Exit game?", style: TextStyle(color: Colors.white)),
          content: Text(
            isOnlineActive
                ? (controller.playerCount > 2
                    ? "Leaving now will remove your pieces and let the remaining players continue."
                    : "Leaving now will end this online match early (no win will be counted).")
                : (controller.isAsyncMatch
                    ? "Your turn-based match is saved on the server. You can resume anytime from the Async tab!"
                    : "The current game progress will be lost."),
            style: const TextStyle(color: Colors.white70),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text("CANCEL", style: TextStyle(color: Colors.white)),
            ),
            TextButton(
              onPressed: () {
                _intentionalExit = true;
                if (isOnlineActive) {
                  controller.onSendMultiplayerAction?.call({"type": "FORFEIT"});
                }
                Navigator.pop(ctx);
                Navigator.pop(context);
              },
              child: Text(
                isOnlineActive ? "LEAVE MATCH" : "QUIT",
                style: const TextStyle(color: Colors.redAccent),
              ),
            ),
          ],
        );
      },
    );
  }
}

void _showOutdatedClientDialog(BuildContext context, String minVersion) {
  showDialog(
    context: context,
    barrierDismissible: false,
    builder: (context) {
      return AlertDialog(
        backgroundColor: const Color(0xFF2C3E50),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(
          children: [
            Icon(Icons.system_update, color: Colors.orangeAccent, size: 28),
            SizedBox(width: 10),
            Text(
              "Update Required",
              style:
                  TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
            ),
          ],
        ),
        content: Text(
          "A new version of Yut Game (v$minVersion) is required to play online. Please update your app to continue.",
          style: const TextStyle(color: Colors.white70, fontSize: 14),
        ),
        actions: [
          TextButton(
            onPressed: () => reloadPage(),
            child: const Text(
              "UPDATE NOW",
              style: TextStyle(
                color: Color(0xFF56AFC1),
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      );
    },
  );
}

// ============================================================================
// SELF-CONTAINED ANIMATED ANIMAL PIECE
// ============================================================================
class AnimatedPiece extends StatefulWidget {
  final String animal;
  final int stackValue;
  final bool isSelectable;
  final double size;

  const AnimatedPiece({
    super.key,
    required this.animal,
    required this.stackValue,
    required this.isSelectable,
    required this.size,
  });

  @override
  State<AnimatedPiece> createState() => _AnimatedPieceState();
}

class _AnimatedPieceState extends State<AnimatedPiece> {
  Timer? _timer;
  int _frame = 0;

  @override
  void initState() {
    super.initState();
    if (widget.isSelectable) {
      _startAnimation();
    }
  }

  @override
  void didUpdateWidget(AnimatedPiece oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isSelectable != oldWidget.isSelectable) {
      if (widget.isSelectable) {
        _startAnimation();
      } else {
        _stopAnimation();
      }
    }
  }

  void _startAnimation() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(milliseconds: 180), (_) {
      if (mounted) {
        setState(() => _frame = (_frame + 1) % 4);
      }
    });
  }

  void _stopAnimation() {
    _timer?.cancel();
    _timer = null;
    if (mounted) {
      setState(() => _frame = 0);
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final shop = Shop.instance;
    String imagePath = widget.isSelectable
        ? shop.getJumpFrames(widget.animal, widget.stackValue)[_frame]
        : shop.getImagePath(widget.animal, widget.stackValue);

    return Image.asset(
      imagePath,
      width: widget.size,
      height: widget.size,
      fit: BoxFit.contain,
      gaplessPlayback: true,
    );
  }
}

class _GooglePlayMark extends StatelessWidget {
  final double size;
  final Color color;

  const _GooglePlayMark({
    required this.size,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _GooglePlayMarkPainter(color),
    );
  }
}

class _GooglePlayMarkPainter extends CustomPainter {
  final Color color;

  const _GooglePlayMarkPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 24.0;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;

    final left = Path()
      ..moveTo(3.0 * s, 3.0 * s)
      ..lineTo(12.8 * s, 12.0 * s)
      ..lineTo(3.0 * s, 21.0 * s)
      ..close();

    final top = Path()
      ..moveTo(4.6 * s, 2.4 * s)
      ..lineTo(16.4 * s, 9.2 * s)
      ..lineTo(13.9 * s, 11.4 * s)
      ..close();

    final bottom = Path()
      ..moveTo(4.6 * s, 21.6 * s)
      ..lineTo(13.9 * s, 12.6 * s)
      ..lineTo(16.4 * s, 14.8 * s)
      ..close();

    final right = Path()
      ..moveTo(17.3 * s, 9.7 * s)
      ..lineTo(20.9 * s, 11.8 * s)
      ..lineTo(20.9 * s, 12.2 * s)
      ..lineTo(17.3 * s, 14.3 * s)
      ..lineTo(14.8 * s, 12.0 * s)
      ..close();

    canvas.drawPath(left, paint);
    canvas.drawPath(top, paint);
    canvas.drawPath(bottom, paint);
    canvas.drawPath(right, paint);
  }

  @override
  bool shouldRepaint(_GooglePlayMarkPainter oldDelegate) =>
      oldDelegate.color != color;
}
