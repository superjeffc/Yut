import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:yut_flutter/domain/computer.dart';
import 'package:yut_flutter/domain/game_controller.dart';
import 'package:yut_flutter/domain/matchmaking_service.dart';
import 'package:yut_flutter/domain/player.dart';
import 'package:yut_flutter/domain/shop.dart';
import 'package:yut_flutter/main.dart';
import 'package:yut_flutter/widgets/multiplayer_hub_dialog.dart';
import 'package:yut_flutter/widgets/sticks_roll_overlay.dart';

void main() {
  group('AI Difficulty & Strategy', () {
    test('Hard AI prioritizes winning finish over stacking', () {
      final players = [Player(), Player()];
      final ai = players[1];
      // AI already has score 3 (needs 1 more to win)
      ai.score = 3;
      ai.numPieces = 4;
      ai.pieces[0].location = 32;
      ai.pieces[1].location = 32;
      ai.pieces[2].location = 32;
      ai.pieces[3].location = 19; // +2 finishes to 32!

      // Even with an opponent or ally elsewhere, finishing to win must be chosen
      final move = Computer.selectMoveDetailed(
        players,
        [2, 0, 0, 0, 0],
        difficulty: AiDifficulty.hard,
        targetScore: 4,
      );
      expect(move, isNotNull);
      expect(move!.pieceIndex, 3);
      expect(move.destination, 32);
    });

    test('Hard AI chooses smaller roll to finish when multiple rolls finish', () {
      final players = [Player(), Player()];
      final ai = players[1];
      ai.pieces[0].location = 0; // On home tile: both +1 and +4 finish to 32!
      ai.numPieces = 1;

      final move = Computer.selectMoveDetailed(
        players,
        [4, 1, 0, 0, 0],
        difficulty: AiDifficulty.hard,
      );
      expect(move, isNotNull);
      expect(move!.destination, 32);
      expect(move.rollUsed, 1);
    });

    test('Hard AI respects 3-piece Blitz targetScore', () {
      final players = [Player(), Player()];
      final ai = players[1];
      ai.score = 2;
      ai.numPieces = 3;
      ai.pieces[0].location = 32;
      ai.pieces[1].location = 32;
      ai.pieces[2].location = 18;
      ai.pieces[3].location = -1; // Should NOT spawn a 4th piece in 3-piece Blitz!

      final move = Computer.selectMoveDetailed(
        players,
        [2, 0, 0, 0, 0],
        difficulty: AiDifficulty.hard,
        targetScore: 3,
      );
      expect(move, isNotNull);
      expect(move!.pieceIndex, 2);
    });
  });

  group('GameController UX Mechanics', () {
    test('Roll filter toggles and move previews report Capture/Shortcut/Finish', () {
      final controller = GameController(isComputerPlaying: false);
      controller.configureLocalTwoPlayer(
        player1Name: "Alice",
        player2Name: "Bob",
        targetPieces: 4,
        enableUndo: true,
      );

      // Place P1 piece at tile 3, P2 piece at tile 5 (shortcut AND capture!)
      controller.players[0].pieces[0].location = 3;
      controller.players[0].numPieces = 1;
      controller.players[1].pieces[0].location = 5;
      controller.players[1].numPieces = 1;
      controller.board.rollArray = [2, 4, 0, 0, 0];
      controller.board.rollIndex = 2;

      controller.selectPiece(0, silent: true);
      expect(controller.highlightedTiles.contains(5), isTrue);
      expect(controller.highlightedTiles.contains(7), isTrue);

      final preview5 = controller.movePreviews[5];
      expect(preview5, isNotNull);
      expect(preview5!.willCapture, isTrue);
      expect(preview5.isShortcut, isTrue);
      expect(preview5.rollUsed, 2);

      // Tap roll slot 1 (roll=4) -> filters to ONLY tile 7!
      controller.toggleRollFilter(1);
      expect(controller.highlightedTiles, {7});

      // Tap roll slot 1 again -> clears filter back to {5, 7}!
      controller.toggleRollFilter(1);
      expect(controller.highlightedTiles, {5, 7});
    });

    test('Local 2P Undo restores piece location and roll array', () async {
      final controller = GameController(isComputerPlaying: false);
      controller.setFastMode(true);
      controller.configureLocalTwoPlayer(
        player1Name: "Alice",
        player2Name: "Bob",
        targetPieces: 4,
        enableUndo: true,
      );

      controller.board.rollArray = [2, 1, 0, 0, 0];
      controller.board.rollIndex = 2;
      controller.selectPiece(-1, silent: true);
      expect(controller.canUndo, isFalse);

      await controller.makeMove(2);
      expect(controller.players[0].pieces[0].location, 2);
      expect(controller.canUndo, isTrue);

      controller.undoLastMove();
      expect(controller.players[0].pieces[0].location, -1);
      expect(controller.players[0].numPieces, 0);
      expect(controller.board.rollArray[0], 2);
      expect(controller.board.rollArray[1], 1);
    });

    test('MatchmakingService decrements online/waiting count immediately on cancelSearch', () {
      final mm = MatchmakingService();
      mm.isSearching = true;
      mm.waitingCount = 1;
      mm.onlineCount = 1;
      mm.activeMatches = 0;

      mm.cancelSearch();
      expect(mm.isSearching, isFalse);
      expect(mm.waitingCount, 0);
      expect(mm.onlineCount, 0);
      mm.dispose();
    });

    test('Daily quests track progress and award coins when claimed', () {
      final shop = Shop.instance;
      final beforeCoins = shop.getCoins();
      shop.recordQuestProgress("captures", amount: 3);
      expect(shop.canClaimQuest("captures"), isTrue);
      final reward = shop.claimQuest("captures");
      expect(reward, 10);
      expect(shop.getCoins(), beforeCoins + 10);
      expect(shop.canClaimQuest("captures"), isFalse);
    });
  });

  group('Widget Rendering & Mobile Layout', () {
    testWidgets('GameScreen renders cleanly on mobile viewport with menu controls',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        MaterialApp(
          home: ChangeNotifierProvider(
            create: (_) => GameController(isComputerPlaying: true),
            child: const Scaffold(body: GameScreen()),
          ),
        ),
      );

      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text("Player 1's Turn"), findsOneWidget);
      // Mobile now ALWAYS has back button, speed button, and menu gear!
      expect(find.byIcon(Icons.arrow_back), findsOneWidget);
      expect(find.byIcon(Icons.tune), findsOneWidget);
      expect(find.byIcon(Icons.speed), findsOneWidget);
      expect(find.text("THROW"), findsOneWidget);
    });

    testWidgets('SticksRollOverlay displays landed wooden sticks and Korean callout',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: SticksRollOverlay(rollValue: 4, showResult: true),
          ),
        ),
      );
      await tester.pump();
      expect(find.text("윷"), findsOneWidget);
      expect(find.text("YUT"), findsOneWidget);
      expect(find.text("+4"), findsOneWidget);

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: SticksRollOverlay(rollValue: -1, showResult: true),
          ),
        ),
      );
      await tester.pump();
      expect(find.text("뒷도"), findsOneWidget);
      expect(find.text("BACK-DO"), findsOneWidget);
      expect(find.text("-1"), findsOneWidget);
    });

    testWidgets('MultiplayerHubDialog renders all 4 online tabs cleanly',
        (WidgetTester tester) async {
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
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.text("Online Hub"), findsOneWidget);
      expect(find.text("Quick"), findsOneWidget);
      expect(find.text("Friend"), findsOneWidget);
      expect(find.text("Async"), findsOneWidget);
      expect(find.text("Ranks"), findsOneWidget);
      expect(find.text("FIND ONLINE MATCH"), findsOneWidget);
      expect(find.text("Play AI While Queued"), findsOneWidget);
      expect(find.text("Instant Match vs Online Bot"), findsOneWidget);

      // Unmount cleanly so MatchmakingService disposes its presence timer
      await tester.pumpWidget(const SizedBox.shrink());
    });
  });
}
