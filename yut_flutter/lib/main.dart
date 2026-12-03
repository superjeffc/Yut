import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';
import 'package:web_socket_channel/web_socket_channel.dart';
import 'domain/board.dart';
import 'domain/game_controller.dart';
import 'domain/matchmaking_service.dart';
import 'domain/shop.dart';
import 'domain/sound_service.dart';
import 'utils/web_interop.dart';
import 'widgets/emote_bar.dart';
import 'widgets/match_found_banner.dart';
import 'widgets/move_path_painter.dart';
import 'widgets/multiplayer_hub_dialog.dart';
import 'widgets/offline_setup_dialog.dart';
import 'widgets/profile_quests_dialog.dart';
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
    final size = MediaQuery.of(context).size;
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
              child: Center(
                child: Container(
                  width: min(size.width, 500),
                  height: size.height * 0.94,
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      // Top Utility Bar: Profile/Quests + Coins + Audio Quick Toggles
                      Row(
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
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFF1F2B34)
                                    .withValues(alpha: 0.85),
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
                                    errorBuilder: (_, __, ___) => const Icon(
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
                                            width: 10,
                                            height: 10,
                                            decoration: const BoxDecoration(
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
                          IconButton(
                            tooltip: "Sound Effects",
                            icon: Icon(
                              shop.getSfxEnabled()
                                  ? Icons.notifications_active
                                  : Icons.notifications_off,
                              color: Colors.white,
                              size: 24,
                            ),
                            onPressed: () {
                              final next = !shop.getSfxEnabled();
                              shop.setSfxEnabled(next);
                              if (next) SoundService.instance.play("tap");
                              setState(() {});
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    next ? "SFX Enabled" : "SFX Muted",
                                  ),
                                  duration: const Duration(seconds: 1),
                                ),
                              );
                            },
                          ),
                          IconButton(
                            tooltip: "Background Music",
                            icon: Icon(
                              shop.getSoundEnabled()
                                  ? Icons.music_note
                                  : Icons.music_off,
                              color: Colors.white,
                              size: 26,
                            ),
                            onPressed: () {
                              bool nextVal = !shop.getSoundEnabled();
                              shop.setSoundEnabled(nextVal);
                              updateMusicPlayback();
                              setState(() {});
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    nextVal ? "Music Unmuted" : "Music Muted",
                                  ),
                                  duration: const Duration(seconds: 1),
                                ),
                              );
                            },
                          ),
                        ],
                      ),

                      // Game Logo
                      Hero(
                        tag: 'logo',
                        child: Container(
                          height: min(145.0, size.height * 0.21),
                          decoration: const BoxDecoration(
                            image: DecorationImage(
                              image: AssetImage("assets/images/yut.png"),
                              fit: BoxFit.contain,
                            ),
                          ),
                        ),
                      ),

                      // Sliding Menu Panels
                      SizedBox(
                        height: 310,
                        child: Stack(
                          children: [
                            // Main Panel
                            AnimatedPositioned(
                              duration: const Duration(milliseconds: 360),
                              curve: Curves.easeInOut,
                              left: _isMenuShifted ? -500 : 0,
                              right: _isMenuShifted ? 500 : 0,
                              child: Column(
                                children: [
                                  _menuButton("START GAME", () {
                                    setState(() => _isMenuShifted = true);
                                    mm.refreshLobbyStatus();
                                  }),
                                  const SizedBox(height: 14),
                                  _menuButton(
                                    "AVATAR SHOP",
                                    () => _showShopDialog(context),
                                  ),
                                  const SizedBox(height: 14),
                                  _menuButton(
                                    "STATS & QUESTS",
                                    () => showProfileAndQuestsDialog(
                                      context,
                                      onCoinsChanged: () => setState(() {}),
                                    ),
                                    badgeText: unclaimedQuests > 0
                                        ? "$unclaimedQuests NEW"
                                        : null,
                                  ),
                                  const SizedBox(height: 14),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: _menuButton(
                                          "RULES",
                                          () => _showHowToPlayDialog(context),
                                          isSecondary: true,
                                          fontSize: 15,
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: _menuButton(
                                          "OPTIONS",
                                          () => _showOptionsDialog(context),
                                          isSecondary: true,
                                          fontSize: 15,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),

                            // Play Mode Panel
                            AnimatedPositioned(
                              duration: const Duration(milliseconds: 360),
                              curve: Curves.easeInOut,
                              left: _isMenuShifted ? 0 : 500,
                              right: _isMenuShifted ? 0 : -500,
                              child: Column(
                                children: [
                                  _menuButton("1 PLAYER (VS AI)", () async {
                                    final setup =
                                        await showSinglePlayerSetupDialog(
                                            context);
                                    if (setup == null || !context.mounted) {
                                      return;
                                    }
                                    controller.configureOfflineSinglePlayer(
                                      difficulty: setup.difficulty,
                                      targetPieces: setup.targetScore,
                                    );
                                    await Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => const GameScreen(),
                                      ),
                                    );
                                    if (mounted) setState(() {});
                                  }),
                                  const SizedBox(height: 14),
                                  _menuButton("2 PLAYERS (LOCAL)", () async {
                                    final setup =
                                        await showLocalTwoPlayerSetupDialog(
                                            context);
                                    if (setup == null || !context.mounted) {
                                      return;
                                    }
                                    controller.configureLocalTwoPlayer(
                                      player1Name: setup.p1Name,
                                      player2Name: setup.p2Name,
                                      targetPieces: setup.targetScore,
                                      enableUndo: setup.allowUndo,
                                    );
                                    await Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => const GameScreen(),
                                      ),
                                    );
                                    if (mounted) setState(() {});
                                  }),
                                  const SizedBox(height: 14),
                                  _menuButton(
                                    "ONLINE PLAY",
                                    () {
                                      showDialog(
                                        context: context,
                                        builder: (_) => MultiplayerHubDialog(
                                          controller: controller,
                                          onOpenGameScreen: () async {
                                            await Navigator.push(
                                              context,
                                              MaterialPageRoute(
                                                builder: (_) =>
                                                    const GameScreen(),
                                              ),
                                            );
                                            if (mounted) setState(() {});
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
                                            : "FRIENDS • ASYNC"),
                                    badgeColor: mm.waitingCount > 0
                                        ? Colors.greenAccent
                                        : Colors.amberAccent,
                                  ),
                                  const SizedBox(height: 14),
                                  _menuButton(
                                    "BACK",
                                    () => setState(() => _isMenuShifted = false),
                                    isSecondary: true,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _menuButton(
    String text,
    VoidCallback onPressed, {
    bool isSecondary = false,
    double fontSize = 17,
    String? badgeText,
    Color badgeColor = Colors.amberAccent,
  }) {
    return Container(
      width: double.infinity,
      height: 52,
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
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(26),
          ),
          textStyle: TextStyle(
            fontSize: fontSize,
            fontWeight: FontWeight.bold,
            letterSpacing: 1.3,
          ),
        ),
        onPressed: () {
          updateMusicPlayback();
          SoundService.instance.play("tap");
          onPressed();
        },
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(
                text,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (badgeText != null) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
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
                    letterSpacing: 0.4,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  // ============================================================================
  // SHOP DIALOG
  // ============================================================================
  void _showShopDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            final shop = Shop.instance;
            final coins = shop.getCoins();
            final selected = shop.getSelectedAnimals();

            return AlertDialog(
              backgroundColor: const Color(0xFF2C3E50),
              title: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    "Avatar Shop",
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF1C40F),
                      borderRadius: BorderRadius.circular(15),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.monetization_on,
                            color: Colors.black, size: 20),
                        const SizedBox(width: 4),
                        Text(
                          "$coins",
                          style: const TextStyle(
                            color: Colors.black,
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              content: SizedBox(
                width: min(MediaQuery.of(context).size.width * 0.92, 460),
                height: 420,
                child: ListView(
                  children: shop.costs.keys.map((animal) {
                    bool isOwn = shop.isUnlocked(animal);
                    int cost = shop.costs[animal]!;
                    bool isP1Selected = selected[0] == animal;
                    bool isP2Selected = selected[1] == animal;

                    return Card(
                      color: const Color(0xFF34495E),
                      margin: const EdgeInsets.symmetric(vertical: 6),
                      child: Padding(
                        padding: const EdgeInsets.all(10),
                        child: Row(
                          children: [
                            Image.asset(
                              shop.getIconImagePath(animal),
                              width: 48,
                              height: 48,
                              errorBuilder: (_, __, ___) => const Icon(
                                Icons.pets,
                                color: Colors.white,
                                size: 36,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  FittedBox(
                                    fit: BoxFit.scaleDown,
                                    alignment: Alignment.centerLeft,
                                    child: Text(
                                      animal,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.bold,
                                        fontSize: 16,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  if (!isOwn)
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Icon(Icons.monetization_on,
                                            color: Colors.amber, size: 14),
                                        const SizedBox(width: 3),
                                        Text(
                                          "$cost coins",
                                          style: const TextStyle(
                                            color: Colors.amberAccent,
                                            fontSize: 12,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ],
                                    )
                                  else
                                    const Text(
                                      "Unlocked",
                                      style: TextStyle(
                                        color: Colors.greenAccent,
                                        fontSize: 12,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            if (!isOwn)
                              ElevatedButton(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: const Color(0xFF27AE60),
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 14, vertical: 8),
                                  minimumSize: const Size(60, 36),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                ),
                                onPressed: coins >= cost
                                    ? () {
                                        if (shop.makePurchase(animal)) {
                                          SoundService.instance
                                              .play("bonus", haptic: true);
                                          setDialogState(() {});
                                          setState(() {});
                                        }
                                      }
                                    : null,
                                child: const Text(
                                  "BUY",
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 13,
                                  ),
                                ),
                              )
                            else
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Text(
                                        "P1",
                                        style: TextStyle(
                                          color: Colors.cyan,
                                          fontSize: 10,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                      SizedBox(
                                        width: 32,
                                        height: 32,
                                        child: Checkbox(
                                          value: isP1Selected,
                                          activeColor: Colors.cyan,
                                          onChanged: (val) async {
                                            if (val == true) {
                                              if (selected[1] == animal) {
                                                shop.switchAvatars();
                                              } else {
                                                shop.changeAvatar(0, animal);
                                              }
                                              await shop.saveAvatars();
                                              setDialogState(() {});
                                              setState(() {});
                                            }
                                          },
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(width: 6),
                                  Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Text(
                                        "P2",
                                        style: TextStyle(
                                          color: Colors.orange,
                                          fontSize: 10,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                      SizedBox(
                                        width: 32,
                                        height: 32,
                                        child: Checkbox(
                                          value: isP2Selected,
                                          activeColor: Colors.orange,
                                          onChanged: (val) async {
                                            if (val == true) {
                                              if (selected[0] == animal) {
                                                shop.switchAvatars();
                                              } else {
                                                shop.changeAvatar(1, animal);
                                              }
                                              await shop.saveAvatars();
                                              setDialogState(() {});
                                            }
                                          },
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                          ],
                        ),
                      ),
                    );
                  }).toList(),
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
              title: const Text(
                "Options",
                style:
                    TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SwitchListTile(
                      activeColor: Colors.cyan,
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
                      activeColor: Colors.cyan,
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
                      activeColor: Colors.amberAccent,
                      title: const Text("Fast Animations (2x)",
                          style: TextStyle(color: Colors.white)),
                      subtitle: const Text("Snappier rolls & AI moves",
                          style: TextStyle(color: Colors.white60, fontSize: 11)),
                      value: controller.isFastMode,
                      onChanged: (val) {
                        setStateDialog(() => controller.setFastMode(val));
                      },
                    ),
                    const Divider(color: Colors.grey),
                    ListTile(
                      leading: const Icon(Icons.cloud_sync, color: Colors.cyan),
                      title: Text(
                        shop.getLinkedEmail() != null
                            ? "Linked: ${shop.getLinkedEmail()}"
                            : "Link Google Account",
                        style: const TextStyle(color: Colors.white),
                      ),
                      onTap: () {
                        Navigator.pop(context);
                        _showLinkAccountDialog(context);
                      },
                    ),
                    const Divider(color: Colors.grey),
                    ListTile(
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
                    ListTile(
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
                                  style:
                                      TextStyle(color: Colors.white, height: 1.4),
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

  void _showLinkAccountDialog(BuildContext context) {
    final shop = Shop.instance;

    showDialog(
      context: context,
      builder: (context) {
        bool isLoading = false;
        bool isCheckingConfig = true;
        String googleClientId = "";
        String errorMessage = "";
        String successMessage = "";

        return StatefulBuilder(
          builder: (context, setStateDialog) {
            bool isLinked = shop.getLinkedEmail() != null;

            void checkGoogleConfig() async {
              try {
                final response = await http
                    .get(Uri.parse("${getApiBaseUrl()}/api/auth?action=client_id"))
                    .timeout(const Duration(seconds: 4));
                if (response.statusCode == 200) {
                  final data = jsonDecode(response.body);
                  googleClientId = data["clientId"] ??
                      "223698446706-nf21ero1897j813o81db0nsmsrhavojs.apps.googleusercontent.com";
                } else {
                  googleClientId =
                      "223698446706-nf21ero1897j813o81db0nsmsrhavojs.apps.googleusercontent.com";
                }
              } catch (_) {
                googleClientId =
                    "223698446706-nf21ero1897j813o81db0nsmsrhavojs.apps.googleusercontent.com";
              }
              if (context.mounted) {
                setStateDialog(() => isCheckingConfig = false);
              }
            }

            if (isCheckingConfig && !isLinked) {
              checkGoogleConfig();
            }

            Future<void> handleGoogleSignIn() async {
              if (googleClientId.isEmpty) {
                setStateDialog(() {
                  errorMessage = "Google Client ID is not configured.";
                });
                return;
              }

              setStateDialog(() {
                isLoading = true;
                errorMessage = "";
                successMessage = "";
              });

              try {
                final completer = Completer<String>();
                triggerGoogleAuth(
                  (String resultStr) {
                    if (!completer.isCompleted) completer.complete(resultStr);
                  },
                  (String errorMsg) {
                    if (!completer.isCompleted) completer.completeError(errorMsg);
                  },
                );

                final resultStr = await completer.future;
                final result = jsonDecode(resultStr);
                final token = result["token"] ?? "";
                final email = result["email"] ?? "";
                final name = result["name"] ?? "";

                await shop.loginAndSyncGoogle(token, email, name);
                if (mounted) setState(() {});
              } catch (e) {
                setStateDialog(() {
                  errorMessage = e.toString().replaceAll("Exception:", "").trim();
                });
              } finally {
                if (context.mounted) {
                  setStateDialog(() => isLoading = false);
                }
              }
            }

            if (isLinked) {
              return AlertDialog(
                backgroundColor: const Color(0xFF2C3E50),
                title: const Text(
                  "Linked Google Account",
                  style: TextStyle(
                      color: Colors.white, fontWeight: FontWeight.bold),
                ),
                content: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      "Linked as: ${shop.getLinkedName() ?? 'Google User'}",
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      shop.getLinkedEmail() ?? "",
                      style: const TextStyle(color: Colors.cyan, fontSize: 14),
                    ),
                    const SizedBox(height: 16),
                    if (isLoading)
                      const Center(
                          child: CircularProgressIndicator(color: Colors.cyan))
                    else if (errorMessage.isNotEmpty)
                      Text(
                        errorMessage,
                        style: const TextStyle(
                            color: Colors.redAccent, fontSize: 12),
                      ),
                  ],
                ),
                actions: [
                  TextButton(
                    onPressed: () {
                      shop.unlinkAccount();
                      setStateDialog(() {});
                    },
                    child: const Text("Unlink",
                        style: TextStyle(color: Colors.orangeAccent)),
                  ),
                  TextButton(
                    onPressed: () {
                      showDialog(
                        context: context,
                        builder: (confirmContext) {
                          return AlertDialog(
                            backgroundColor: const Color(0xFF2C3E50),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                            title: const Row(
                              children: [
                                Icon(Icons.warning_amber_rounded,
                                    color: Colors.redAccent, size: 28),
                                SizedBox(width: 10),
                                Text(
                                  "Delete Account?",
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                            content: const Text(
                              "Are you sure you want to permanently delete your linked account and cloud save data? This action cannot be undone.",
                              style: TextStyle(
                                color: Colors.white70,
                                fontSize: 13,
                                height: 1.4,
                              ),
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(confirmContext),
                                child: const Text("CANCEL",
                                    style: TextStyle(
                                        color: Colors.grey,
                                        fontWeight: FontWeight.bold)),
                              ),
                              ElevatedButton(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: Colors.redAccent,
                                  foregroundColor: Colors.white,
                                ),
                                onPressed: () async {
                                  Navigator.pop(confirmContext);
                                  setStateDialog(() => isLoading = true);
                                  await shop.deleteAccountAndCloudData();
                                  setStateDialog(() => isLoading = false);
                                },
                                child: const Text("DELETE PERMANENTLY",
                                    style:
                                        TextStyle(fontWeight: FontWeight.bold)),
                              ),
                            ],
                          );
                        },
                      );
                    },
                    child: const Text("Delete Account",
                        style: TextStyle(color: Colors.redAccent)),
                  ),
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text("Close",
                        style: TextStyle(color: Colors.white)),
                  ),
                ],
              );
            }

            return AlertDialog(
              backgroundColor: const Color(0xFF2C3E50),
              title: const Text(
                "Link Google Account",
                style:
                    TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    "Link your Google account to sync coins, avatars, and stats across Web and Android.",
                    style: TextStyle(
                        color: Colors.white70, fontSize: 13, height: 1.4),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 24),
                  if (isCheckingConfig || isLoading)
                    const CircularProgressIndicator(color: Colors.cyan)
                  else
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: Colors.black87,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 20, vertical: 12),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8)),
                      ),
                      icon: Image.asset(
                        "assets/images/google_logo.png",
                        width: 20,
                        height: 20,
                      ),
                      label: const Text("Sign In with Google",
                          style: TextStyle(fontWeight: FontWeight.bold)),
                      onPressed: handleGoogleSignIn,
                    ),
                  if (errorMessage.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    Text(
                      errorMessage,
                      style: const TextStyle(
                          color: Colors.redAccent, fontSize: 12),
                      textAlign: TextAlign.center,
                    ),
                  ],
                  if (successMessage.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    Text(
                      successMessage,
                      style: const TextStyle(
                          color: Colors.greenAccent, fontSize: 12),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text("Cancel",
                      style: TextStyle(color: Colors.white)),
                ),
              ],
            );
          },
        );
      },
    );
  }
}

void _showHowToPlayDialog(BuildContext context) {
  showDialog(
    context: context,
    builder: (context) {
      return AlertDialog(
        backgroundColor: const Color(0xFF2C3E50),
        title: const Text(
          "How To Play",
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
        content: SizedBox(
          width: min(MediaQuery.of(context).size.width * 0.9, 460),
          height: MediaQuery.of(context).size.height * 0.68,
          child: Scrollbar(
            child: ListView(
              padding: const EdgeInsets.only(right: 8),
              children: [
                Image.asset(
                  "assets/images/banner.png",
                  height: 95,
                  fit: BoxFit.contain,
                  errorBuilder: (_, __, ___) => const SizedBox(),
                ),
                const SizedBox(height: 14),
                const Text(
                  "OBJECTIVE\n\nBe the first player to move all of your pieces (4 in Standard, 3 in Blitz) around the board and cross home.\n\n"
                  "ROLL PHASE\n\nTap THROW to toss 4 wooden Yut sticks. Rolling Yut (+4), Mo (+5), or capturing an opponent grants a bonus roll! Tap the stick overlay anytime to speed through.\n",
                  style: TextStyle(color: Colors.white, fontSize: 14, height: 1.45),
                ),
                const Text(
                  "MOVE PHASE & PRO TIPS\n\n"
                  "• Tap any jumping piece (or + New Piece) to see dotted path previews and tile badges (Capture, Stack, Shortcut, Finish).\n"
                  "• Tap a roll circle at the bottom to filter moves for that specific roll.\n"
                  "• Landing on orange corners or the center opens faster diagonal shortcuts!\n",
                  style: TextStyle(color: Colors.white, fontSize: 14, height: 1.45),
                ),
                Image.asset(
                  "assets/images/yellow_tile_example.png",
                  height: 220,
                  fit: BoxFit.contain,
                  errorBuilder: (_, __, ___) => const SizedBox(),
                ),
                const SizedBox(height: 14),
                const Text(
                  "POSSIBLE ROLLS & ODDS\n\n"
                  "• 뒷도 Back-Do (-1): 6.25%\n"
                  "• 도 Do (+1): 18.75%\n"
                  "• 개 Gae (+2): 37.50%\n"
                  "• 걸 Geol (+3): 25.00%\n"
                  "• 윷 Yut (+4, Bonus Roll): 6.25%\n"
                  "• 모 Mo (+5, Bonus Roll): 6.25%\n\n"
                  "COINS & QUESTS\n\n"
                  "• Online / Friend / Online Bot Win: 5 Coins (Loss: 2)\n"
                  "• Vs AI Win: Easy 2 / Normal 3 / Hard 5 Coins (Loss: 1)\n"
                  "• Complete Daily Quests in Stats & Quests for bonus coins!\n",
                  style: TextStyle(color: Colors.white, fontSize: 14, height: 1.45),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("GOT IT", style: TextStyle(color: Colors.cyanAccent)),
          ),
        ],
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

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    _blinkTimer = Timer.periodic(const Duration(milliseconds: 580), (_) {
      if (mounted) {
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

    // Restore saved offline avatar selection after multiplayer / async / bot backfill
    final c = _controllerRef;
    if (c != null && (c.isMultiplayer || c.isAsyncMatch || c.isOnlineBotBackfill)) {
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
    } else if (state == AppLifecycleState.resumed) {
      updateMusicPlayback();
    }
  }

  Map<int, Offset> _calculateTileOffsets(double width, double height) {
    double boardSize = height * 0.56;
    if (boardSize > width - 16) boardSize = width - 16;
    if (boardSize > height - 255) boardSize = height - 255;
    if (boardSize < 210) boardSize = 210;

    double padding = boardSize / 50.0;
    double space = boardSize / 25.0;
    double tileSize = (boardSize - padding * 2 - space * 5) / 6;
    double centerY = height * 0.43;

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

                double boardSize = height * 0.56;
                if (boardSize > width - 16) boardSize = width - 16;
                if (boardSize > height - 255) boardSize = height - 255;
                if (boardSize < 210) boardSize = 210;
                double padding = boardSize / 50.0;
                double tileSize =
                    (boardSize - padding * 2 - (boardSize / 25.0) * 5) / 6;

                final offsets = _calculateTileOffsets(width, height);
                final selectedAvatars = shop.getSelectedAnimals();

                bool isRollButtonVisible =
                    (controller.board.rollEmpty() ||
                            controller.tipsText == "Roll again!") &&
                        controller.isLocalHumanTurn &&
                        !controller.isRollInProgress &&
                        !controller.isMoveInProgress &&
                        !controller.isGameOver;

                double avatarWidth = width < 450 ? 24 : 36;
                double textFontSize = width < 450 ? 11 : 14;
                double starSize = width < 450 ? 12 : 16;
                double pieceSize = width < 450 ? 12 : 17;
                double spacing = width < 450 ? 3 : 7;

                final double topBarHeight = min(68.0, max(52.0, height * 0.088));
                final int secsLeft = _secondsRemaining(controller.turnDeadline);

                return Stack(
                  children: [
                    // Background Board
                    Positioned.fill(
                      child: GestureDetector(
                        onTap: () {
                          if (!controller.isLocalHumanTurn) return;
                          if (controller.selectedPieceIndex != null) {
                            controller.cancelSelection();
                          }
                        },
                        child: Image.asset(
                          "assets/images/board_clear.png",
                          fit: BoxFit.cover,
                        ),
                      ),
                    ),

                    // 1. Board Lines
                    if (offsets.containsKey(10) &&
                        offsets.containsKey(0) &&
                        offsets.containsKey(15))
                      Positioned(
                        left: offsets[10]!.dx + tileSize / 2,
                        top: offsets[10]!.dy + tileSize / 2,
                        width: offsets[0]!.dx - offsets[10]!.dx,
                        height: offsets[15]!.dy - offsets[10]!.dy,
                        child: Opacity(
                          opacity: 0.5,
                          child: Image.asset(
                            "assets/images/board_lines.png",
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
                            opacity: 0.6,
                            child: Image.asset("assets/images/arrow.png"),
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

                    // 5. Finish Overlay Trigger
                    if (controller.highlightedTiles.contains(32) &&
                        offsets.containsKey(0))
                      Positioned(
                        left: offsets[0]!.dx - tileSize * 0.8,
                        top: offsets[0]!.dy + tileSize + 6,
                        width: tileSize * 2,
                        height: tileSize,
                        child: InkWell(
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
                              ),
                              if (controller.movePreviews[32] != null)
                                Positioned(
                                  top: -8,
                                  child: _buildTileBadge(
                                      controller.movePreviews[32]!),
                                ),
                            ],
                          ),
                        ),
                      ),

                    // 6. Active Pieces on the Board
                    ...() {
                      final List<Map<String, int>> renderList = [];
                      for (int pIdx = 0; pIdx < 2; pIdx++) {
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
                        final animal = selectedAvatars[pIdx];

                        if (piece.location == -1 || piece.location == 32) {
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

                        return AnimatedPositioned(
                          key: ValueKey("piece_${pIdx}_$pieceIdx"),
                          duration: Duration(
                              milliseconds: controller.isFastMode ? 100 : 165),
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
                                  : null,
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

                    // 7. Top Player Stat Bars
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
                            opacity: controller.turn == 0 ? 1.0 : 0.48,
                            child: Container(
                              width: width / 2.04,
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 8),
                              decoration: const BoxDecoration(
                                image: DecorationImage(
                                  image: AssetImage("assets/images/bar1.png"),
                                  fit: BoxFit.fill,
                                ),
                              ),
                              child: Row(
                                children: [
                                  Image.asset(
                                    shop.getIconImagePath(selectedAvatars[0]),
                                    width: avatarWidth,
                                  ),
                                  SizedBox(width: spacing),
                                  Flexible(
                                    child: Text(
                                      controller.p1Name,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: textFontSize,
                                      ),
                                    ),
                                  ),
                                  SizedBox(width: spacing),
                                  ...List.generate(
                                    controller.players[0].score,
                                    (_) => Icon(Icons.star,
                                        color: Colors.amber, size: starSize),
                                  ),
                                  ...List.generate(
                                    max(
                                      0,
                                      controller.targetScore -
                                          controller.players[0].numPieces,
                                    ),
                                    (_) => Padding(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 1),
                                      child: Image.asset(
                                        shop.getImagePath(selectedAvatars[0], 1),
                                        width: pieceSize,
                                        height: pieceSize,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          // P2 Bar (Right)
                          Opacity(
                            opacity: controller.turn == 1 ? 1.0 : 0.48,
                            child: SizedBox(
                              width: width / 2.04,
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
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 8),
                                    child: Row(
                                      mainAxisAlignment: MainAxisAlignment.end,
                                      children: [
                                        ...List.generate(
                                          max(
                                            0,
                                            controller.targetScore -
                                                controller.players[1].numPieces,
                                          ),
                                          (_) => Padding(
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 1),
                                            child: Image.asset(
                                              shop.getImagePath(
                                                  selectedAvatars[1], 1),
                                              width: pieceSize,
                                              height: pieceSize,
                                            ),
                                          ),
                                        ),
                                        ...List.generate(
                                          controller.players[1].score,
                                          (_) => Icon(Icons.star,
                                              color: Colors.amber,
                                              size: starSize),
                                        ),
                                        SizedBox(width: spacing),
                                        Flexible(
                                          child: Text(
                                            controller.p2Name,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontWeight: FontWeight.bold,
                                              fontSize: textFontSize,
                                            ),
                                          ),
                                        ),
                                        SizedBox(width: spacing),
                                        Image.asset(
                                          shop.getIconImagePath(
                                              selectedAvatars[1]),
                                          width: avatarWidth,
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),

                    // 7b. Online Turn Countdown Bar (under top stat bars)
                    if (controller.isMultiplayer &&
                        controller.turnDeadline != null &&
                        !controller.waitingForOpponent &&
                        !controller.isGameOver)
                      Positioned(
                        left: controller.turn == 0 ? 6 : width / 2 + 4,
                        top: topBarHeight + 2,
                        width: width / 2 - 10,
                        child: _buildTurnTimerBar(
                          secsLeft,
                          controller.turnDurationSec,
                        ),
                      ),

                    // 7c. Universal Mobile + Desktop In-Game Utility Bar!
                    Positioned(
                      left: 10,
                      right: 10,
                      top: topBarHeight + 12,
                      child: Row(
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

                    // 7d. Floating Emote Bubbles
                    if (controller.p1Emote != null)
                      Positioned(
                        left: 14,
                        top: topBarHeight + 52,
                        child: EmoteBubble(emoteId: controller.p1Emote!),
                      ),
                    if (controller.p2Emote != null)
                      Positioned(
                        right: 14,
                        top: topBarHeight + 52,
                        child: EmoteBubble(
                          emoteId: controller.p2Emote!,
                          alignRight: true,
                        ),
                      ),

                    // 7e. Opponent Reconnecting / Self Reconnecting Grace Banner
                    if (controller.opponentReconnecting || _isReconnectingSelf)
                      Positioned(
                        top: topBarHeight + 54,
                        left: 16,
                        right: 16,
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
                                        : "Opponent reconnecting... (${controller.reconnectSecondsLeft}s grace)",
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

                    // 8. Clearer "+ New Piece" Trigger Button
                    if (controller.players[controller.turn].numPieces <
                            controller.targetScore &&
                        controller.board.getPosRollCount() > 0 &&
                        !controller.board.rollEmpty() &&
                        controller.isLocalHumanTurn &&
                        !controller.isMoveInProgress &&
                        !isRollButtonVisible)
                      Positioned(
                        left: width / 2 - 58,
                        bottom: 52,
                        width: 116,
                        height: 48,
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
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            decoration: BoxDecoration(
                              color: controller.selectedPieceIndex == -1
                                  ? const Color(0xFF56AFC1)
                                  : const Color(0xFF243442)
                                      .withValues(alpha: 0.92),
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
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                AnimatedPiece(
                                  animal: selectedAvatars[controller.turn],
                                  stackValue: 1,
                                  isSelectable: true,
                                  size: 32,
                                ),
                                const SizedBox(width: 6),
                                const Text(
                                  "+ New",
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
                      left: 18,
                      right: 18,
                      bottom: 108,
                      child: Center(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 7,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFF1A252F)
                                .withValues(alpha: 0.82),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.14),
                            ),
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                controller.statusText,
                                style: const TextStyle(
                                  fontSize: 17,
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                ),
                                textAlign: TextAlign.center,
                              ),
                              if (controller.tipsText.isNotEmpty) ...[
                                const SizedBox(height: 2),
                                Text(
                                  controller.tipsText,
                                  style: const TextStyle(
                                    fontSize: 13,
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
                            backgroundColor: controller.turn == 0
                                ? const Color(0xFF56AFC1)
                                : const Color(0xFFE57C38),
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

                    // 11b. Async Match Waiting Action Bar (when waiting on opponent's turn)
                    if (controller.isAsyncMatch &&
                        !controller.isGameOver &&
                        controller.turn != controller.myPlayerIndex)
                      Positioned(
                        left: 16,
                        right: 16,
                        bottom: 52,
                        child: Center(
                          child: Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            alignment: WrapAlignment.center,
                            children: [
                              ElevatedButton.icon(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: const Color(0xFF56AFC1),
                                  foregroundColor: Colors.white,
                                ),
                                icon: const Icon(Icons.copy, size: 16),
                                label: const Text("Copy Invite Link"),
                                onPressed: () async {
                                  final link =
                                      "${getShareBaseUrl()}/?async=${controller.asyncCode}";
                                  await Clipboard.setData(
                                      ClipboardData(text: link));
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                            "Copied link for ${controller.asyncCode}!"),
                                      ),
                                    );
                                  }
                                },
                              ),
                              OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: Colors.white,
                                  side: const BorderSide(color: Colors.white38),
                                ),
                                icon: _isRefreshingAsync
                                    ? const SizedBox(
                                        width: 14,
                                        height: 14,
                                        child: CircularProgressIndicator(
                                            strokeWidth: 2),
                                      )
                                    : const Icon(Icons.refresh, size: 16),
                                label: const Text("Check Turn"),
                                onPressed: _isRefreshingAsync
                                    ? null
                                    : () => _refreshAsyncState(controller),
                              ),
                            ],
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

                    // 12b. Private Friend Room Waiting Modal
                    if (controller.waitingForOpponent &&
                        controller.isPrivateRoom &&
                        !controller.isGameOver)
                      Positioned.fill(
                        child: Container(
                          color: Colors.black.withValues(alpha: 0.72),
                          child: Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 380),
                              child: Card(
                                color: const Color(0xFF243442),
                                margin: const EdgeInsets.all(20),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.all(22),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(Icons.link,
                                          color: Colors.cyanAccent, size: 40),
                                      const SizedBox(height: 10),
                                      const Text(
                                        "Waiting for Friend...",
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontSize: 20,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                      const SizedBox(height: 6),
                                      const Text(
                                        "Share this room code or invite link so your friend can join directly:",
                                        style: TextStyle(
                                          color: Colors.white70,
                                          fontSize: 13,
                                        ),
                                        textAlign: TextAlign.center,
                                      ),
                                      const SizedBox(height: 16),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 22,
                                          vertical: 12,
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
                                        child: SelectableText(
                                          controller.multiplayerRoomId ?? "",
                                          style: const TextStyle(
                                            color: Colors.amberAccent,
                                            fontSize: 28,
                                            fontWeight: FontWeight.w900,
                                            letterSpacing: 5,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 16),
                                      Row(
                                        children: [
                                          Expanded(
                                            child: OutlinedButton.icon(
                                              style: OutlinedButton.styleFrom(
                                                foregroundColor:
                                                    Colors.cyanAccent,
                                                side: const BorderSide(
                                                    color: Colors.cyanAccent),
                                              ),
                                              icon: const Icon(Icons.copy,
                                                  size: 16),
                                              label: const Text("Copy Code"),
                                              onPressed: () async {
                                                await Clipboard.setData(
                                                  ClipboardData(
                                                    text: controller
                                                            .multiplayerRoomId ??
                                                        "",
                                                  ),
                                                );
                                                if (context.mounted) {
                                                  ScaffoldMessenger.of(context)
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
                                              ),
                                              icon: const Icon(Icons.share,
                                                  size: 16),
                                              label: const Text("Copy Link"),
                                              onPressed: () async {
                                                final url =
                                                    "${getShareBaseUrl()}/?room=${controller.multiplayerRoomId}";
                                                await Clipboard.setData(
                                                  ClipboardData(text: url),
                                                );
                                                if (context.mounted) {
                                                  ScaffoldMessenger.of(context)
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
                                      const SizedBox(height: 12),
                                      TextButton(
                                        onPressed: () {
                                          _intentionalExit = true;
                                          Navigator.pop(context);
                                        },
                                        child: const Text(
                                          "Cancel Room",
                                          style: TextStyle(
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

                    // 13. Game Over Panel (With Online Rematch!)
                    if (controller.isGameOver)
                      Positioned.fill(
                        child: Container(
                          color: Colors.black87,
                          child: Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 400),
                              child: Card(
                                color: const Color(0xFF2C3E50),
                                margin: const EdgeInsets.all(24),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 28,
                                    vertical: 24,
                                  ),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Text(
                                        "GAME OVER",
                                        style: TextStyle(
                                          fontSize: 26,
                                          color: Colors.white,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                      const SizedBox(height: 14),
                                      Text(
                                        _gameOverHeadline(controller),
                                        style: const TextStyle(
                                          fontSize: 18,
                                          color: Colors.amber,
                                          fontWeight: FontWeight.w600,
                                        ),
                                        textAlign: TextAlign.center,
                                      ),
                                      const SizedBox(height: 14),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 16,
                                          vertical: 8,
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
                                              width: 22,
                                              height: 22,
                                              errorBuilder: (_, __, ___) =>
                                                  const Icon(
                                                Icons.monetization_on,
                                                color: Colors.amber,
                                                size: 22,
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            Text(
                                              "+${controller.lastAwardedCoins > 0 ? controller.lastAwardedCoins : 1} Coins Earned!",
                                              style: const TextStyle(
                                                fontSize: 15,
                                                color: Colors.amberAccent,
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      if (controller.isMultiplayer &&
                                          controller.opponentRematchRequested &&
                                          !controller.myRematchRequested) ...[
                                        const SizedBox(height: 12),
                                        const Text(
                                          "Opponent wants a rematch!",
                                          style: TextStyle(
                                            color: Colors.greenAccent,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ],
                                      if (controller.isMultiplayer &&
                                          controller.myRematchRequested) ...[
                                        const SizedBox(height: 12),
                                        const Text(
                                          "Waiting for opponent to accept rematch...",
                                          style: TextStyle(
                                            color: Colors.cyanAccent,
                                            fontSize: 13,
                                          ),
                                        ),
                                      ],
                                      if (controller.isMultiplayer &&
                                          controller.opponentDeclinedRematch) ...[
                                        const SizedBox(height: 12),
                                        const Text(
                                          "Opponent left the room.",
                                          style: TextStyle(
                                            color: Colors.white60,
                                            fontSize: 13,
                                          ),
                                        ),
                                      ],
                                      const SizedBox(height: 22),
                                      Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.spaceEvenly,
                                        children: [
                                          if (!controller.isMultiplayer &&
                                              !controller.isAsyncMatch)
                                            ElevatedButton(
                                              style: ElevatedButton.styleFrom(
                                                backgroundColor:
                                                    const Color(0xFF56AFC1),
                                                foregroundColor: Colors.white,
                                              ),
                                              onPressed: () {
                                                controller.resetGame();
                                              },
                                              child: const Text(
                                                "PLAY AGAIN",
                                                style: TextStyle(
                                                    fontWeight: FontWeight.bold),
                                              ),
                                            ),
                                          if (controller.isMultiplayer &&
                                              controller.statusText !=
                                                  "Opponent Forfeited!" &&
                                              !controller
                                                  .opponentDeclinedRematch)
                                            ElevatedButton.icon(
                                              style: ElevatedButton.styleFrom(
                                                backgroundColor:
                                                    const Color(0xFF27AE60),
                                                foregroundColor: Colors.white,
                                              ),
                                              icon: const Icon(Icons.replay,
                                                  size: 18),
                                              label: Text(
                                                controller.myRematchRequested
                                                    ? "REQUESTED"
                                                    : (controller
                                                            .opponentRematchRequested
                                                        ? "ACCEPT"
                                                        : "REMATCH"),
                                                style: const TextStyle(
                                                    fontWeight: FontWeight.bold),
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
                                                  fontWeight: FontWeight.bold),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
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
      if (controller.statusText == "Opponent Forfeited!") {
        return "Opponent forfeited. Congratulations, you won!";
      }
      final winIdx = controller.winnerIndex ??
          (controller.players[0].hasWon(targetScore: controller.targetScore)
              ? 0
              : 1);
      return winIdx == controller.myPlayerIndex
          ? "Congratulations, you won!"
          : "${winIdx == 0 ? controller.p1Name : controller.p2Name} wins!";
    }
    if (controller.isComputerPlaying) {
      return controller.players[0].hasWon(targetScore: controller.targetScore)
          ? "Congratulations, you won!"
          : "${controller.p2Name} wins!";
    }
    return controller.players[0].hasWon(targetScore: controller.targetScore)
        ? "${controller.p1Name} Wins!"
        : "${controller.p2Name} Wins!";
  }

  Widget _buildTileBadge(MovePreviewInfo preview) {
    String label = preview.rollUsed > 0 ? "+${preview.rollUsed}" : "-1";
    Color bg = const Color(0xFF1A2630);
    Color fg = Colors.white;

    if (preview.isFinish) {
      label = "⭐ GOAL";
      bg = const Color(0xFFF1C40F);
      fg = Colors.black;
    } else if (preview.willCapture) {
      label = "⚔️ $label";
      bg = const Color(0xFFE74C3C);
    } else if (preview.willStack) {
      label = "📚 $label";
      bg = const Color(0xFF2980B9);
    } else if (preview.isShortcut) {
      label = "↗ $label";
      bg = const Color(0xFF27AE60);
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.white70, width: 1),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.4),
            blurRadius: 4,
          ),
        ],
      ),
      child: Text(
        label,
        style: TextStyle(
          color: fg,
          fontSize: 9.5,
          fontWeight: FontWeight.w900,
        ),
      ),
    );
  }

  Widget _buildTurnTimerBar(int secsLeft, int totalSecs) {
    final ratio = totalSecs > 0 ? (secsLeft / totalSecs).clamp(0.0, 1.0) : 0.0;
    final Color barColor = secsLeft <= 7
        ? Colors.redAccent
        : (secsLeft <= 15 ? Colors.amberAccent : Colors.cyanAccent);

    return Row(
      children: [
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
          padding: EdgeInsets.symmetric(
            horizontal: label != null ? 10 : 8,
            vertical: 7,
          ),
          decoration: BoxDecoration(
            color: const Color(0xFF1F2B34).withValues(alpha: 0.88),
            borderRadius: BorderRadius.circular(18),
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
            children: [
              Icon(icon, color: accent, size: 18),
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
            return SafeArea(
              child: Padding(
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
                      activeColor: Colors.cyanAccent,
                      title: const Text("Background Music",
                          style: TextStyle(color: Colors.white)),
                      value: shop.getSoundEnabled(),
                      onChanged: (v) {
                        setSheetState(() => shop.setSoundEnabled(v));
                        updateMusicPlayback();
                      },
                    ),
                    SwitchListTile(
                      activeColor: Colors.cyanAccent,
                      title: const Text("Sound Effects (SFX)",
                          style: TextStyle(color: Colors.white)),
                      value: shop.getSfxEnabled(),
                      onChanged: (v) {
                        setSheetState(() => shop.setSfxEnabled(v));
                        if (v) SoundService.instance.play("tap");
                      },
                    ),
                    SwitchListTile(
                      activeColor: Colors.amberAccent,
                      title: const Text("Fast Speed (2x)",
                          style: TextStyle(color: Colors.white)),
                      value: controller.isFastMode,
                      onChanged: (v) {
                        setSheetState(() => controller.setFastMode(v));
                      },
                    ),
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
    final email = Uri.encodeComponent(
      shop.getLinkedEmail() ?? "anon_${shop.getPlayerId()}",
    );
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
      "/api/ws/game?room=$room&playerIndex=$pIndexParam&playerId=$playerId&email=$email&name=$name&avatar=$avatar&mode=$mode&targetScore=${controller.targetScore}&clientVersion=${GameController.appVersion}",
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
            controller.setWaitingForOpponentState(
              assignedIndex: (data["assignedIndex"] as num?)?.toInt(),
            );
            return;
          }

          if (type == "init") {
            _reconnectAttempts = 0;
            if (_isReconnectingSelf) {
              setState(() => _isReconnectingSelf = false);
            }
            if (data["assignedIndex"] != null) {
              controller.myPlayerIndex = (data["assignedIndex"] as num).toInt();
            }

            final players = data["players"] as List;
            final p1Profile = players[0] as Map<String, dynamic>;
            final p2Profile = players[1] as Map<String, dynamic>;
            controller.p1Name = (p1Profile["name"] ?? "Player 1").toString();
            controller.p2Name = (p2Profile["name"] ?? "Player 2").toString();

            String p1Avatar = (p1Profile["avatar"] ?? "Seal").toString();
            String p2Avatar = (p2Profile["avatar"] ?? "Penguin").toString();

            if (p1Avatar.toLowerCase() == p2Avatar.toLowerCase()) {
              p2Avatar =
                  (p1Avatar.toLowerCase() == "penguin") ? "Seal" : "Penguin";
            }

            shop.changeAvatar(0, p1Avatar);
            shop.changeAvatar(1, p2Avatar);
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

          if (type == "turn_timeout") {
            final pIdx = (data["playerIndex"] as num?)?.toInt() ?? 0;
            final who = pIdx == controller.myPlayerIndex
                ? "Your turn timed out!"
                : "Opponent's turn timed out!";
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
                      ? "You timed out twice and forfeited the match."
                      : "Opponent timed out twice. You win!",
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
            controller.setReconnectStatus(true, grace);
            _reconnectGraceTimer?.cancel();
            _reconnectGraceTimer =
                Timer.periodic(const Duration(seconds: 1), (t) {
              if (!mounted || !controller.opponentReconnecting) {
                t.cancel();
                return;
              }
              final next = max(0, controller.reconnectSecondsLeft - 1);
              controller.setReconnectStatus(true, next);
            });
            return;
          }

          if (type == "opponent_reconnected") {
            _reconnectGraceTimer?.cancel();
            controller.setReconnectStatus(false, 0);
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text("Opponent reconnected!"),
                duration: Duration(seconds: 2),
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
            if (pIdx != controller.myPlayerIndex) {
              controller.setOpponentRematchRequested();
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
                  content: Text("Opponent disconnected. You win by forfeit!"),
                ),
              );
              controller.handleForfeitWin();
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
      final oppIdx = (controller.myPlayerIndex + 1) % 2;
      final oldRollsLength = controller.board.rollIndex;
      final newRolls = (stateToProcess["rollsLeft"] as List?) ?? [];
      final lastMove = stateToProcess["lastMove"] as Map<String, dynamic>?;

      // 1. If opponent rolled sticks, animate opponent roll + landed reveal
      if (controller.turn == oppIdx &&
          newRolls.length > oldRollsLength &&
          lastMove == null) {
        final newRollVal = controller.getRollValue(newRolls.last.toString());
        controller.setOpponentRollVisual(
          inProgress: true,
          showResult: false,
          rollValue: newRollVal,
          status:
              "${oppIdx == 0 ? controller.p1Name : controller.p2Name} is throwing...",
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

      // 2. If opponent moved a piece, animate along the exact server-reported lastMove path!
      if (lastMove != null &&
          (lastMove["playerIndex"] as num?)?.toInt() == oppIdx) {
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
                ? "Leaving now will forfeit this online match."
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
                isOnlineActive ? "FORFEIT & QUIT" : "QUIT",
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
    );
  }
}
