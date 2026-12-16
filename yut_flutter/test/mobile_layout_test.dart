import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:yut_flutter/domain/computer.dart';
import 'package:yut_flutter/domain/game_controller.dart';
import 'package:yut_flutter/domain/matchmaking_service.dart';
import 'package:yut_flutter/domain/shop.dart';
import 'package:yut_flutter/main.dart';
import 'package:yut_flutter/widgets/match_found_banner.dart';
import 'package:yut_flutter/widgets/multiplayer_hub_dialog.dart';
import 'package:yut_flutter/widgets/offline_setup_dialog.dart';
import 'package:yut_flutter/widgets/profile_quests_dialog.dart';
import 'package:yut_flutter/widgets/shop_hub_dialog.dart';
import 'package:yut_flutter/widgets/sticks_roll_overlay.dart';

const List<Size> kStressViewports = [
  Size(320, 568), // iPhone SE (1st gen) — ultra narrow & short
  Size(360, 640), // Compact Android
  Size(390, 844), // iPhone 14
  Size(667, 375), // Landscape phone
  Size(1280, 800), // Desktop
];

void main() {
  group('Exhaustive Mobile & Responsive Layout Overflow Audit', () {
    for (final vp in kStressViewports) {
      testWidgets('TitleScreen (Main & Play Mode panels) zero overflow at $vp',
          (WidgetTester tester) async {
        tester.view.physicalSize = vp;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        await tester.pumpWidget(
          MultiProvider(
            providers: [
              ChangeNotifierProvider(
                create: (_) => GameController(isComputerPlaying: true),
              ),
              ChangeNotifierProvider(create: (_) => MatchmakingService()),
            ],
            child: const MaterialApp(home: TitleScreen()),
          ),
        );
        await tester.pump(const Duration(milliseconds: 200));

        expect(find.text("START GAME"), findsOneWidget);

        // Shift into Play Mode panel
        await tester.tap(find.text("START GAME"));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 450));
        expect(find.text("ONLINE PLAY"), findsOneWidget);

        // Return to main panel and open Shop, Rules, and Options on narrow phones!
        if (vp.width <= 360) {
          await tester.tap(find.text("BACK"));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 450));

          await tester.tap(find.text("SHOP & GACHA"));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 300));
          expect(find.text("Shop & Gacha"), findsOneWidget);

          // Verify all 3 Shop tabs (Avatars, Boards, Gacha) zero overflow on ultra-narrow screens!
          await tester.tap(find.text("Boards"));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 250));
          expect(find.text("Classic Snow"), findsOneWidget);

          await tester.tap(find.text("Gacha"));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 250));
          expect(find.text("Critter Capsule"), findsOneWidget);

          await tester.tap(find.text("CLOSE"));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 300));

          await tester.tap(find.text("LEADERBOARD"));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 300));
          expect(find.text("Leaderboard"), findsOneWidget);
          expect(find.textContaining("Username:"), findsOneWidget);
          await tester.tap(find.text("CLOSE"));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 300));

          await tester.tap(find.text("RULES"));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 300));
          expect(find.text("How To Play"), findsOneWidget);
          await tester.tap(find.text("GOT IT"));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 300));

          await tester.tap(find.text("OPTIONS"));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 300));
          expect(find.text("Options"), findsOneWidget);
          await tester.tap(find.text("Sync Across Devices"));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 300));
          expect(find.text("GENERATE SYNC KEY"), findsOneWidget);
          expect(find.text("LINK THIS DEVICE"), findsOneWidget);
          await tester.tap(find.text("CLOSE"));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 300));
        }

        await tester.pumpWidget(const SizedBox.shrink());
      });
    }

    for (final vp in const [
      Size(320, 568),
      Size(360, 640),
      Size(375, 667),
      Size(390, 664),
      Size(390, 844),
      Size(768, 1024),
      Size(1280, 800),
    ]) {
      testWidgets(
          'GameScreen zero overflow & non-overlapping HUD bands and Finish Gate at $vp',
          (WidgetTester tester) async {
        tester.view.physicalSize = vp;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final controller = GameController(isComputerPlaying: true);
        controller.configureOfflineSinglePlayer(
          difficulty: AiDifficulty.hard,
          targetPieces: 4,
          playerName: "LongPlayerName123",
        );
        // Simulate multiplayer HUD active simultaneously (turn timer + emotes + tile badges + finish trigger!)
        controller.isMultiplayer = true;
        controller.myPlayerIndex = 0;
        controller.turn = 0;
        controller.turnDeadline =
            DateTime.now().add(const Duration(seconds: 28));
        controller.players[0].pieces[0].location = 0;
        controller.players[0].numPieces = 1;
        controller.players[1].pieces[0].location = 5;
        controller.players[1].numPieces = 1;
        controller.board.rollArray = [1, 4, 0, 0, 0];
        controller.board.rollIndex = 2;
        controller.selectPiece(0, silent: true);
        controller.p1Emote = "nice_roll";
        controller.p2Emote = "nooo";

        await tester.pumpWidget(
          MaterialApp(
            home: ChangeNotifierProvider.value(
              value: controller,
              child: const GameScreen(),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 250));

        // Verify zero overlap between Utility Bar Back icon, Status Pill, and Top Bar
        final backRect = tester.getRect(find.byIcon(Icons.arrow_back));
        final speedRect = tester.getRect(find.byIcon(Icons.speed));
        final statusRect = tester.getRect(find.text(controller.statusText));

        expect(backRect.top, greaterThanOrEqualTo(54.0));
        expect(speedRect.top, closeTo(backRect.top, 2.0));
        expect(statusRect.top, greaterThan(backRect.bottom));
        expect(statusRect.bottom, lessThan(vp.height - 95.0));

        // Verify Finish Goal gate NEVER overlaps the board (Start tile 0) or Status Pill!
        final finishFinder = find.byWidgetPredicate(
          (w) =>
              w is Image &&
              w.image is AssetImage &&
              ((w.image as AssetImage).assetName == "assets/images/finish1.png" ||
                  (w.image as AssetImage).assetName == "assets/images/finish2.png"),
        );
        final startTileFinder = find.byWidgetPredicate(
          (w) =>
              w is Image &&
              w.image is AssetImage &&
              (w.image as AssetImage).assetName == "assets/images/start_tile.png",
        );
        expect(finishFinder, findsOneWidget);
        expect(startTileFinder, findsOneWidget);
        final finishRect = tester.getRect(finishFinder);
        final startRect = tester.getRect(startTileFinder);
        // Start banner is inset by tileSize/8 inside tile 0, so approximate full tile 0 bounds:
        final tile0Pad = startRect.width / 6.0;
        final tile0Rect = startRect.inflate(tile0Pad);
        expect(
          finishRect.overlaps(tile0Rect),
          isFalse,
          reason: "Finish gate $finishRect must not overlap tile 0 $tile0Rect at $vp",
        );
        final bool clearlyBelow = finishRect.top >= tile0Rect.bottom + 12.0;
        final bool clearlyRight = finishRect.left >= tile0Rect.right + 14.0;
        expect(
          clearlyBelow || clearlyRight,
          isTrue,
          reason:
              "Finish gate $finishRect should sit cleanly away from tile 0 $tile0Rect at $vp",
        );
        expect(
          finishRect.bottom,
          lessThanOrEqualTo(statusRect.top + 2.0),
          reason: "Finish gate $finishRect must stay above status pill $statusRect at $vp",
        );

        // Verify Async Waiting Action Bar fits on 1 row without overlapping Status Pill
        controller.isMultiplayer = false;
        controller.isAsyncMatch = true;
        controller.asyncCode = "YUT999";
        controller.myPlayerIndex = 0;
        controller.turn = 1;
        controller.isGameOver = false;
        controller.waitingForOpponent = false;
        controller.setReconnectStatus(false, 0);
        await tester.pump(const Duration(milliseconds: 100));
        expect(find.text("Share Link"), findsOneWidget);
        expect(find.text("Check Turn"), findsOneWidget);
        final shareRect = tester.getRect(find.text("Share Link"));
        final checkRect = tester.getRect(find.text("Check Turn"));
        expect(shareRect.top, closeTo(checkRect.top, 2.0));
        expect(shareRect.top, greaterThan(statusRect.bottom - 2.0));

        // Restore multiplayer for waiting modal + game over modal checks
        controller.isAsyncMatch = false;
        controller.isMultiplayer = true;

        // Now verify Private Room Waiting Modal at this viewport
        controller.isPrivateRoom = true;
        controller.multiplayerRoomId = "K7M2P9";
        controller.setWaitingForOpponentState(assignedIndex: 0);
        await tester.pump(const Duration(milliseconds: 100));
        expect(find.text("Waiting for Friend..."), findsOneWidget);
        expect(find.text("Copy Code"), findsOneWidget);
        expect(find.text("Copy Link"), findsOneWidget);

        // Now verify Game Over Modal with Rematch + Quit + More Games promos at this viewport
        controller.waitingForOpponent = false;
        controller.isGameOver = true;
        controller.winnerIndex = 0;
        controller.lastAwardedCoins = 5;
        controller.setOpponentRematchRequested();
        await tester.pump(const Duration(milliseconds: 100));
        expect(find.text("GAME OVER"), findsOneWidget);
        expect(find.text("QUIT"), findsOneWidget);
        expect(find.text("MORE GAMES BY JEFF"), findsOneWidget);
        expect(find.text("Play Word Frog"), findsOneWidget);
        expect(find.text("Play Cat Crew"), findsOneWidget);

        await tester.pumpWidget(const SizedBox.shrink());
      });
    }

    for (final vp in const [Size(320, 568), Size(360, 640), Size(390, 844)]) {
      testWidgets('MultiplayerHubDialog all 4 tabs zero overflow at $vp',
          (WidgetTester tester) async {
        tester.view.physicalSize = vp;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final controller = GameController(isComputerPlaying: true);

        await tester.pumpWidget(
          MultiProvider(
            providers: [
              ChangeNotifierProvider.value(value: controller),
              ChangeNotifierProvider(create: (_) => MatchmakingService()),
            ],
            child: MaterialApp(
              home: Scaffold(
                body: MultiplayerHubDialog(
                  controller: controller,
                  onOpenGameScreen: () {},
                  onOutdatedClient: (_) {},
                ),
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 150));

        // Tab 1: Quick Match
        expect(find.text("FIND ONLINE MATCH"), findsOneWidget);

        // Tab 2: Friend Room
        await tester.tap(find.text("Friend"));
        await tester.pumpAndSettle();
        expect(find.text("CREATE FRIEND ROOM"), findsOneWidget);
        expect(find.text("JOIN"), findsOneWidget);

        // Tab 3: Async Turn-Based
        await tester.tap(find.text("Async"));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.text("New Turn-Based Match"), findsOneWidget);

        // Tab 4: Leaderboard (verify Username bar + inline edit zero overflow!)
        await tester.tap(find.text("Ranks"));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.textContaining("Username:"), findsOneWidget);
        await tester.tap(find.text("Edit"));
        await tester.pump();
        expect(find.text("SAVE"), findsOneWidget);

        await tester.pumpWidget(const SizedBox.shrink());
      });

      testWidgets(
          'Offline Setup, Profile/Quests, SticksRoll, and MatchFoundBanner zero overflow at $vp',
          (WidgetTester tester) async {
        tester.view.physicalSize = vp;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        // 1. Landed Sticks Overlay (widest label: 뒷도 BACK-DO -1)
        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: SticksRollOverlay(rollValue: -1, showResult: true),
            ),
          ),
        );
        await tester.pump();
        expect(find.text("BACK-DO"), findsOneWidget);

        // 2. GlobalMatchmakingOverlay with Match Found banner
        final mm = MatchmakingService();
        mm.pendingMatch = PendingMatch(
          roomId: "room_test",
          playerIndex: 0,
          opponentName: "VeryLongOpponentNickname",
          opponentAvatar: "Husky",
          foundAt: DateTime.now(),
        );
        mm.pendingSecondsLeft = 10;

        await tester.pumpWidget(
          ChangeNotifierProvider.value(
            value: mm,
            child: MaterialApp(
              home: GlobalMatchmakingOverlay(
                onAcceptMatch: (_) {},
                child: const Scaffold(body: SizedBox.expand()),
              ),
            ),
          ),
        );
        await tester.pump();
        expect(find.text("Match Found! (10s)"), findsOneWidget);
        mm.dispose();

        // 3. SinglePlayerSetupDialog
        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (ctx) => Scaffold(
                body: ElevatedButton(
                  onPressed: () => showSinglePlayerSetupDialog(ctx),
                  child: const Text("OPEN_1P"),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text("OPEN_1P"));
        await tester.pumpAndSettle();
        expect(find.text("1 Player vs AI"), findsOneWidget);
        await tester.tap(find.text("CANCEL"));
        await tester.pumpAndSettle();

        // 4. LocalTwoPlayerSetupDialog
        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (ctx) => Scaffold(
                body: ElevatedButton(
                  onPressed: () => showLocalTwoPlayerSetupDialog(ctx),
                  child: const Text("OPEN_2P"),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text("OPEN_2P"));
        await tester.pumpAndSettle();
        expect(find.text("Local Pass & Play"), findsOneWidget);
        await tester.tap(find.text("CANCEL"));
        await tester.pumpAndSettle();

        // 5. ProfileQuestsDialog (with a claimable quest!)
        Shop.instance.recordQuestProgress("bonus_rolls", amount: 2);
        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (ctx) => Scaffold(
                body: ElevatedButton(
                  onPressed: () => showProfileAndQuestsDialog(ctx),
                  child: const Text("OPEN_PROFILE"),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text("OPEN_PROFILE"));
        await tester.pumpAndSettle();
        expect(find.text("CAREER STATS"), findsOneWidget);
        expect(find.text("DAILY QUESTS"), findsOneWidget);
        await tester.tap(find.text("CLOSE"));
        await tester.pumpAndSettle();

        // 6. ShopHubDialog Multi-Series Gacha + Animal Splash Art Preview (Shop & Gacha) zero overflow!
        Shop.instance.resetCosmeticsForTest(coins: 120);
        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (ctx) => Scaffold(
                body: ElevatedButton(
                  onPressed: () => showShopHubDialog(ctx, initialTab: 0),
                  child: const Text("OPEN_GACHA"),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text("OPEN_GACHA"));
        await tester.pumpAndSettle();

        // Tap a shop avatar in Avatars tab -> opens large Splash Art Preview!
        await tester.tap(find.text("Seal"));
        await tester.pumpAndSettle();
        expect(find.text("FREE STARTER"), findsOneWidget);
        expect(find.text("Tap to hop"), findsOneWidget);
        expect(find.text("4×"), findsOneWidget);
        expect(find.text("Goal"), findsNothing);
        // Switch pose to 4× and 3×, verify zero overflow
        await tester.tap(find.text("4×"));
        await tester.pumpAndSettle();
        await tester.tap(find.text("3×"));
        await tester.pumpAndSettle();
        await tester.tap(find.byIcon(Icons.close));
        await tester.pumpAndSettle();

        // Switch to Boards tab and tap a board to open large Board Preview (zero overflow!)
        await tester.tap(find.text("Boards"));
        await tester.pumpAndSettle();
        await tester.tap(find.text("Classic Snow"));
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.text("DEFAULT BOARD"), findsOneWidget);
        expect(find.text("Clean Art"), findsOneWidget);
        await tester.tap(find.byIcon(Icons.close));
        await tester.pump(const Duration(milliseconds: 250));

        // Switch to Gacha tab
        await tester.tap(find.text("Gacha"));
        await tester.pumpAndSettle();
        expect(find.text("Critter Capsule"), findsOneWidget);

        // Tap a locked Gacha critter -> opens large Splash Art Preview even when locked!
        await tester.ensureVisible(find.text("Axolotl"));
        await tester.pumpAndSettle();
        await tester.tap(find.text("Axolotl"));
        await tester.pumpAndSettle();
        expect(find.text("LOCKED"), findsOneWidget);
        expect(find.text("Tap to hop"), findsOneWidget);
        await tester.tap(find.byIcon(Icons.close));
        await tester.pumpAndSettle();

        // Switch to the Limited-Time Winter Holiday Gacha series, preview Reindeer, and pull a capsule!
        if (find.text("Holiday").evaluate().isNotEmpty) {
          await tester.ensureVisible(find.text("Holiday"));
          await tester.pumpAndSettle();
          await tester.tap(find.text("Holiday"));
          await tester.pumpAndSettle();
          expect(find.text("Winter Holiday Capsule"), findsOneWidget);
          expect(find.text("Reindeer"), findsOneWidget);
          await tester.ensureVisible(find.text("Reindeer"));
          await tester.pumpAndSettle();
          await tester.tap(find.text("Reindeer"));
          await tester.pumpAndSettle();
          expect(find.text("LIMITED HOLIDAY"), findsWidgets);
          expect(
            find.text("Rosy-nosed reindeer wrapped in a cozy scarf"),
            findsOneWidget,
          );
          await tester.tap(find.byIcon(Icons.close));
          await tester.pumpAndSettle();
        }

        await tester.ensureVisible(find.textContaining("OPEN CAPSULE"));
        await tester.pumpAndSettle();
        await tester.tap(find.textContaining("OPEN CAPSULE"));
        await tester.pump(const Duration(milliseconds: 600));
        await tester.pumpAndSettle();
        if (find.text("AWESOME!").evaluate().isNotEmpty) {
          await tester.tap(find.text("AWESOME!"));
        } else {
          await tester.tap(find.text("NICE!"));
        }
        await tester.pumpAndSettle();
        await tester.tap(find.text("CLOSE"));
        await tester.pumpAndSettle();
        Shop.instance.resetCosmeticsForTest(coins: 0);
      });
    }
  });
}
