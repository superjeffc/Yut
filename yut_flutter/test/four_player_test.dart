import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:yut_flutter/domain/computer.dart';
import 'package:yut_flutter/domain/game_controller.dart';
import 'package:yut_flutter/domain/matchmaking_service.dart';
import 'package:yut_flutter/domain/shop.dart';
import 'package:yut_flutter/main.dart';
import 'package:yut_flutter/widgets/multiplayer_hub_dialog.dart';
import 'package:yut_flutter/widgets/offline_setup_dialog.dart';

void main() {
  group('4-Player Free-for-All Engine & AI Tests', () {
    test('4-player turn rotation wraps 0->1->2->3->0 and skips eliminated seats',
        () async {
      final c = GameController(isComputerPlaying: false);
      c.configureLocalParty(
        names: const ["Alice", "Bob", "Cara", "Dan"],
        isBots: const [false, false, false, false],
        avatars: const ["Seal", "Penguin", "Rabbit", "Bird"],
        difficulty: AiDifficulty.normal,
        targetPieces: 4,
        enableUndo: true,
      );

      expect(c.playerCount, 4);
      expect(c.players.length, 4);
      expect(c.turn, 0);

      await c.endTurn();
      expect(c.turn, 1);
      await c.endTurn();
      expect(c.turn, 2);
      await c.endTurn();
      expect(c.turn, 3);
      await c.endTurn();
      expect(c.turn, 0);

      // Eliminate seat 1 and seat 2 -> turn jumps from 0 straight to 3
      c.eliminatedPlayers[1] = true;
      c.eliminatedPlayers[2] = true;
      await c.endTurn();
      expect(c.turn, 3);
      await c.endTurn();
      expect(c.turn, 0);
    });

    test('4-player FFA capture removes any opponent piece and grants bonus roll',
        () async {
      final c = GameController(isComputerPlaying: false);
      c.configureLocalParty(
        names: const ["Alice", "Bob", "Cara", "Dan"],
        isBots: const [false, false, false, false],
        avatars: const ["Seal", "Penguin", "Rabbit", "Bird"],
        difficulty: AiDifficulty.normal,
        targetPieces: 4,
        enableUndo: true,
      );

      // Put Player 3 (index 2) stacked piece (value 2) on tile 3
      c.players[2].pieces[0].location = 3;
      c.players[2].pieces[0].addValue(1);
      c.recalculatePlayerStats();
      expect(c.players[2].numPieces, 2);

      // Player 1 (turn 0) rolls Geol (3) and enters onto tile 3
      c.board.rollArray = [3, 0, 0, 0, 0];
      c.board.rollIndex = 1;
      c.selectPiece(-1, silent: true);
      expect(c.movePreviews[3]?.willCapture, isTrue);

      await c.makeMove(3, forcedRollUsed: 3);

      // Player 3's stacked piece captured & returned off-board; Player 1 stays on turn!
      expect(c.players[2].pieces[0].location, -1);
      expect(c.players[2].pieces[0].value, 1);
      expect(c.players[2].numPieces, 0);
      expect(c.players[0].pieces[0].location, 3);
      expect(c.turn, 0);
      expect(c.tipsText, "Roll again!");
      expect(c.statusText, contains("Cara"));

      // Undo restores all 4 players cleanly!
      expect(c.canUndo, isTrue);
      c.undoLastMove();
      expect(c.players[2].pieces[0].location, 3);
      expect(c.players[2].pieces[0].value, 2);
      expect(c.players[0].pieces[0].location, -1);
      expect(c.turn, 0);
    });

    test('AI evaluates captures across all 3 opponents in 4-player FFA', () {
      final c = GameController(isComputerPlaying: true);
      c.configureOfflineSinglePlayer(
        difficulty: AiDifficulty.hard,
        targetPieces: 4,
        playerCount: 4,
      );

      // Put Bot 3 (index 3) at tile 1, and Player 3 (index 2) at tile 4
      c.players[3].pieces[0].location = 1;
      c.players[2].pieces[0].location = 4;
      c.recalculatePlayerStats();

      final decision = Computer.selectMoveDetailed(
        c.players,
        [3, 0, 0, 0, 0],
        difficulty: AiDifficulty.hard,
        targetScore: 4,
        aiPlayerIndex: 3,
      );

      expect(decision, isNotNull);
      expect(decision!.pieceIndex, 0);
      expect(decision.destination, 4);
    });

    test('Distinct avatar resolution guarantees 4 unique sprites for new profiles',
        () {
      final resolved =
          GameController.resolveDistinctAvatars(const ["Seal", "Seal"], 4);
      expect(resolved.length, 4);
      expect(resolved.toSet().length, 4);
      for (final av in resolved) {
        expect(Shop.instance.assetPrefixes.containsKey(av), isTrue);
      }
    });

    test('Private room codes are strictly 4 digits with no letters', () {
      final digitOnly = RegExp(r'^\d{4}$');
      final generated = <String>{};
      for (int i = 0; i < 500; i++) {
        final code = MatchmakingService.generatePrivateRoomCode();
        expect(digitOnly.hasMatch(code), isTrue, reason: 'Invalid code: $code');
        generated.add(code);
      }
      expect(generated.length, greaterThan(400));
    });

    test('4-player online state sync tracks all seats, eliminations, and seat 3 win',
        () {
      final c = GameController(isComputerPlaying: false);
      c.configureOnlineMatch(
        roomId: "4829",
        playerIndex: 2,
        privateRoom: true,
        targetPieces: 3,
        maxPlayers: 4,
      );
      c.applyOnlinePlayers(
        const [
          {"name": "Alice", "avatar": "Seal"},
          {"name": "Bob", "avatar": "Seal"},
          {"name": "Cara", "avatar": "Seal"},
          {"name": "Dan", "avatar": "Penguin"},
        ],
        assignedIndex: 2,
        roomMaxPlayers: 4,
      );

      expect(c.playerCount, 4);
      expect(c.getActiveAvatars().toSet().length, 4);

      c.syncMultiplayerState({
        "turn": 3,
        "playerCount": 4,
        "maxPlayers": 4,
        "targetScore": 3,
        "eliminatedPlayers": [false, true, false, false],
        "playerPieces": [
          [5, -1, -1, -1],
          [-1, -1, -1, -1],
          [32, 32, 32, -1],
          [10, 12, -1, -1],
        ],
        "playerValues": [
          [1, 1, 1, 1],
          [1, 1, 1, 1],
          [1, 1, 1, 1],
          [1, 1, 1, 1],
        ],
        "rollsLeft": [],
        "isGameOver": true,
        "winnerIndex": 2,
      });

      expect(c.isGameOver, isTrue);
      expect(c.endedWithoutCompletion, isFalse);
      expect(c.winnerIndex, 2);
      expect(c.isPlayerEliminated(1), isTrue);
      expect(c.players[2].score, 3);
      expect(c.lastAwardedCoins, 5);
    });

    test('1v3 AI FFA awards bonus win coins for extra bots', () async {
      final c = GameController(isComputerPlaying: true);
      c.configureOfflineSinglePlayer(
        difficulty: AiDifficulty.hard,
        targetPieces: 3,
        playerCount: 4,
      );
      c.players[0].pieces[0].location = 32;
      c.players[0].pieces[1].location = 32;
      c.players[0].pieces[2].location = 0;
      c.recalculatePlayerStats();

      c.board.rollArray = [1, 0, 0, 0, 0];
      c.board.rollIndex = 1;
      c.selectPiece(2, silent: true);
      await c.makeMove(32, forcedRollUsed: 1);

      expect(c.isGameOver, isTrue);
      expect(c.winnerIndex, 0);
      // Hard AI (5) + 2 extra bots = 7 coins!
      expect(c.lastAwardedCoins, 7);
    });
  });

  group('4-Player Responsive UI & Overflow Audit', () {
    for (final vp in const [
      Size(320, 568),
      Size(360, 640),
      Size(390, 844),
      Size(667, 375),
      Size(1280, 800),
    ]) {
      testWidgets('4P GameScreen HUD, waiting room, and standings zero overflow at $vp',
          (WidgetTester tester) async {
        tester.view.physicalSize = vp;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final controller = GameController(isComputerPlaying: false);
        controller.configureOnlineMatch(
          roomId: "4829",
          playerIndex: 0,
          privateRoom: true,
          targetPieces: 4,
          maxPlayers: 4,
        );
        controller.applyOnlinePlayers(
          const [
            {"name": "AliceLongName", "avatar": "Seal"},
            {"name": "Bob", "avatar": "Penguin"},
            {"name": "Cara", "avatar": "Rabbit"},
            {"name": "Dan", "avatar": "Bird"},
          ],
          assignedIndex: 0,
          roomMaxPlayers: 4,
        );
        controller.turn = 0;
        controller.turnDeadline =
            DateTime.now().add(const Duration(seconds: 25));
        controller.players[0].pieces[0].location = 0;
        controller.players[1].pieces[0].location = 5;
        controller.players[2].pieces[0].location = 10;
        controller.players[3].pieces[0].location = 22;
        controller.recalculatePlayerStats();
        controller.board.rollArray = [1, 2, 0, 0, 0];
        controller.board.rollIndex = 2;
        controller.selectPiece(0, silent: true);
        controller.playerEmotes[0] = "nice_roll";
        controller.playerEmotes[2] = "lets_go";

        await tester.pumpWidget(
          MaterialApp(
            home: ChangeNotifierProvider.value(
              value: controller,
              child: const GameScreen(),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 250));

        // All 4 players rendered cleanly in top HUD
        expect(find.textContaining("AliceLongName"), findsWidgets);
        expect(find.text("Bob"), findsOneWidget);
        expect(find.text("Cara"), findsWidgets);
        expect(find.text("Dan"), findsOneWidget);

        // Verify 4P Private Room Waiting Modal with roster + Host Start Now button
        controller.setWaitingForOpponentState(
          assignedIndex: 0,
          roomMaxPlayers: 4,
          hostSeatIndex: 0,
          playersList: const [
            {"seat": 0, "name": "AliceLongName", "avatar": "Seal", "connected": true},
            {"seat": 1, "name": "Bob", "avatar": "Penguin", "connected": true},
          ],
        );
        await tester.pump(const Duration(milliseconds: 120));
        expect(find.text("Waiting for Friends (2/4)..."), findsOneWidget);
        expect(find.text("START NOW (2 PLAYERS)"), findsOneWidget);

        // Verify 4P Game Over Modal with standings + multi-player rematch text
        controller.waitingForOpponent = false;
        controller.isGameOver = true;
        controller.winnerIndex = 2;
        controller.players[2].score = 4;
        controller.players[0].score = 2;
        controller.lastAwardedCoins = 2;
        controller.setOpponentRematchRequested(
          playerIndex: 2,
          readySeats: {1, 2},
          neededCount: 4,
        );
        await tester.pump(const Duration(milliseconds: 120));
        expect(find.text("GAME OVER"), findsOneWidget);
        expect(find.text("Cara wins!"), findsOneWidget);
        expect(find.text("2/4 players want a rematch!"), findsOneWidget);

        await tester.pumpWidget(const SizedBox.shrink());
      });
    }

    testWidgets(
        'Setup dialogs (1P vs AI 4P, Local Pass & Play 4P mixed AI, Friend Room 4P) zero overflow at 320x568',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      // 1. SinglePlayerSetupDialog -> switch to 4P FFA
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
      await tester.tap(find.text("4P FFA"));
      await tester.pumpAndSettle();
      expect(find.textContaining("You vs 3 AI rivals"), findsOneWidget);
      await tester.tap(find.text("CANCEL"));
      await tester.pumpAndSettle();

      // 2. LocalTwoPlayerSetupDialog -> switch to 4P FFA & toggle AI seat
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (ctx) => Scaffold(
              body: ElevatedButton(
                onPressed: () => showLocalTwoPlayerSetupDialog(ctx),
                child: const Text("OPEN_LOCAL"),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text("OPEN_LOCAL"));
      await tester.pumpAndSettle();
      await tester.tap(find.text("4P FFA"));
      await tester.pumpAndSettle();
      expect(find.text("Player 4"), findsWidgets);
      await tester.tap(find.text("P").first);
      await tester.pumpAndSettle();
      expect(find.text("BOT DIFFICULTY"), findsOneWidget);
      await tester.tap(find.text("CANCEL"));
      await tester.pumpAndSettle();

      // 3. MultiplayerHubDialog Friend Tab -> select 4P FFA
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
      await tester.tap(find.text("Friend"));
      await tester.pumpAndSettle();
      await tester.tap(find.text("4P FFA"));
      await tester.pumpAndSettle();
      expect(find.text("CREATE FRIEND ROOM"), findsOneWidget);
      expect(
        find.text("Share a 4-digit code or direct link for 2–4 players."),
        findsOneWidget,
      );

      // Verify room code input strips letters, caps at 4 digits, and validates
      final roomField = find.byType(TextField);
      await tester.ensureVisible(roomField);
      await tester.pumpAndSettle();
      await tester.enterText(roomField, "A0B4C2D99");
      await tester.pump();
      expect(find.text("0429"), findsOneWidget);

      // Short code (<4 digits) should be rejected with a SnackBar
      await tester.enterText(roomField, "123");
      await tester.pump();
      await tester.ensureVisible(find.text("JOIN"));
      await tester.pumpAndSettle();
      await tester.tap(find.text("JOIN"));
      await tester.pump();
      expect(find.text("Please enter a 4-digit room code."), findsOneWidget);
      expect(controller.multiplayerRoomId, isNull);

      // Valid 4-digit code (with leading zero) joins the private room
      await tester.enterText(roomField, "0429");
      await tester.pump();
      await tester.tap(find.text("JOIN"));
      await tester.pumpAndSettle();
      expect(controller.multiplayerRoomId, "0429");
      expect(controller.isPrivateRoom, isTrue);

      await tester.pumpWidget(const SizedBox.shrink());
    });
  });
}
