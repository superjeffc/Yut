import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:yut_flutter/domain/board.dart';
import 'package:yut_flutter/domain/computer.dart';
import 'package:yut_flutter/domain/game_controller.dart';
import 'package:yut_flutter/domain/matchmaking_service.dart';
import 'package:yut_flutter/domain/player.dart';
import 'package:yut_flutter/domain/shop.dart';
import 'package:yut_flutter/main.dart';
import 'package:yut_flutter/widgets/ambient_board_particles.dart';
import 'package:yut_flutter/widgets/animal_preview_dialog.dart';
import 'package:yut_flutter/widgets/board_preview_dialog.dart';
import 'package:yut_flutter/widgets/more_games_promo.dart';
import 'package:yut_flutter/widgets/multiplayer_hub_dialog.dart';
import 'package:yut_flutter/widgets/piece_move_overlay.dart';
import 'package:yut_flutter/widgets/sticks_roll_overlay.dart';

void main() {
  setUp(() {
    Shop.instance.setSfxEnabled(false);
    Shop.instance.setFastMode(false);
  });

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

    test('Avatar shop has updated pricing, 15 shop + 18 multi-series gacha space-free avatars, and all sprite assets bundled', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      final shop = Shop.instance;
      const expectedShopAnimals = [
        "Seal",
        "Penguin",
        "Rabbit",
        "Bird",
        "Hedgehog",
        "Cat",
        "Fennec-Fox",
        "Otter",
        "Polar-Bear",
        "Shiba",
        "Leopard",
        "Panda",
        "Husky",
        "Red-Panda",
        "Capybara",
      ];
      const expectedClassicGacha = [
        "Axolotl",
        "Corgi",
        "Quokka",
        "Tanuki",
        "Sea-Bunny",
        "Baby-Dragon",
      ];
      const expectedHolidayGacha = [
        "Reindeer",
        "Snow-Owl",
        "Ginger-Bear",
        "Festive-Cat",
        "Arctic-Fox",
        "Snow-Bunny",
      ];
      const expectedNewYearGacha = [
        "Snow-Monkey",
        "Lucky-Magpie",
        "Hanbok-Tiger",
        "Red-Crane",
        "Lucky-Lamb",
        "Golden-Lion",
      ];

      expect(shop.costs.keys.toList(), expectedShopAnimals);
      expect(
        Shop.gachaAnimals.map((g) => g.id).toList(),
        [...expectedClassicGacha, ...expectedHolidayGacha, ...expectedNewYearGacha],
      );
      expect(
        shop.assetPrefixes.keys.toList(),
        [
          ...expectedShopAnimals,
          ...expectedClassicGacha,
          ...expectedHolidayGacha,
          ...expectedNewYearGacha,
        ],
      );
      expect(shop.costs["Seal"], 0);
      expect(shop.costs["Penguin"], 0);

      for (final animal in shop.allAnimals) {
        expect(animal.contains(RegExp(r'\s')), isFalse,
            reason: "$animal must not contain whitespace for space-delimited sync");
        if (shop.costs.containsKey(animal) &&
            animal != "Seal" &&
            animal != "Penguin") {
          expect(shop.costs[animal]!, greaterThanOrEqualTo(35),
              reason: "$animal price should reflect daily quest economy");
        }
        // Verify icon, goal, and all 4 stack jump sprites load cleanly
        await rootBundle.load(shop.getIconImagePath(animal));
        await rootBundle.load(shop.getGoalImagePath(animal));
        for (int stack = 1; stack <= 4; stack++) {
          for (final frame in shop.getJumpFrames(animal, stack).toSet()) {
            await rootBundle.load(frame);
          }
        }
      }
    });

    test('Board backgrounds catalog loads all assets and handles buy/equip cleanly', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      final shop = Shop.instance;
      shop.resetCosmeticsForTest(coins: 100);

      expect(Shop.boardBackgrounds.length, 8);
      expect(shop.getSelectedBackgroundId(), "classic_snow");
      expect(shop.isBackgroundUnlocked("classic_snow"), isTrue);
      expect(shop.isBackgroundUnlocked("hanok_wood"), isFalse);

      // Verify every board background has a space-free id and bundled image asset
      for (final bg in Shop.boardBackgrounds) {
        expect(bg.id.contains(RegExp(r'\s')), isFalse);
        await rootBundle.load(bg.assetPath);
      }

      // Cannot buy background exceeding coins
      expect(shop.purchaseBackground("northern_aurora"), isFalse);
      expect(shop.getCoins(), 100);

      // Buy Cozy Hanok Wood (60 coins) -> deducts coins, unlocks & auto-equips
      expect(shop.purchaseBackground("hanok_wood"), isTrue);
      expect(shop.getCoins(), 40);
      expect(shop.isBackgroundUnlocked("hanok_wood"), isTrue);
      expect(shop.getSelectedBackgroundId(), "hanok_wood");

      // Duplicate purchase rejected
      expect(shop.purchaseBackground("hanok_wood"), isFalse);
      expect(shop.getCoins(), 40);

      // Can switch back to Classic Snow and back to Hanok Wood
      shop.selectBackground("classic_snow");
      expect(shop.getSelectedBackgroundId(), "classic_snow");
      shop.selectBackground("hanok_wood");
      expect(shop.getSelectedBackgroundId(), "hanok_wood");
    });

    test('Gacha enforces exclusive unlock, soft/hard pity at 10, coin rebates, and completion lock', () {
      final shop = Shop.instance;
      shop.resetCosmeticsForTest(coins: 20);

      // Gacha-exclusive animals cannot be bought directly via makePurchase
      expect(shop.makePurchase("Axolotl"), isFalse);
      expect(shop.isUnlocked("Axolotl"), isFalse);

      // Insufficient coins (< 30) returns null
      expect(shop.pullGacha(), isNull);

      // Verify soft & hard pity probability curve
      expect(Shop.getNewAnimalChanceForPull(1), 0.20);
      expect(Shop.getNewAnimalChanceForPull(6), 0.20);
      expect(Shop.getNewAnimalChanceForPull(7), 0.35);
      expect(Shop.getNewAnimalChanceForPull(8), 0.55);
      expect(Shop.getNewAnimalChanceForPull(9), 0.75);
      expect(Shop.getNewAnimalChanceForPull(10), 1.00);

      // Deterministic worst-case RNG (always rolls 0.999 so misses pulls 1..9)
      final unluckyRng = _FixedDoubleRandom(0.999);
      shop.resetCosmeticsForTest(coins: 2000);

      for (int pull = 1; pull <= 9; pull++) {
        final res = shop.pullGacha(rng: unluckyRng);
        expect(res, isNotNull);
        expect(res!.outcome, isNot(GachaPullOutcome.newAnimal));
        expect(res.coinsRefunded, greaterThanOrEqualTo(10));
        expect(res.pityAfter, pull);
        expect(shop.getGachaPity(), pull);
      }

      // Soft pity active on pulls 7..9, hard pity ready at pity == 9!
      expect(shop.isSoftPityActive(), isTrue);
      expect(shop.isNextPullHardPity(), isTrue);

      // 10th pull MUST trigger hard pity and unlock a NEW unowned gacha animal
      final hardPityRes = shop.pullGacha(rng: unluckyRng);
      expect(hardPityRes, isNotNull);
      expect(hardPityRes!.outcome, GachaPullOutcome.newAnimal);
      expect(hardPityRes.triggeredHardPity, isTrue);
      expect(hardPityRes.animal, isNotNull);
      expect(shop.isUnlocked(hardPityRes.animal!.id), isTrue);
      expect(shop.getUnlockedAvatars(), contains(hardPityRes.animal!.id));
      expect(shop.getGachaPity(), 0);

      // Now use lucky RNG (0.01) to collect the remaining 5 exclusive animals
      final luckyRng = _FixedDoubleRandom(0.01);
      for (int i = 0; i < 5; i++) {
        final res = shop.pullGacha(rng: luckyRng);
        expect(res, isNotNull);
        expect(res!.outcome, GachaPullOutcome.newAnimal);
      }
      expect(shop.isGachaComplete(seriesId: Shop.defaultGachaSeriesId), isTrue);
      expect(
        shop.getUnlockedGachaAnimals(seriesId: Shop.defaultGachaSeriesId).length,
        6,
      );

      // Pulling after collection complete returns null and spends 0 coins
      final coinsAfterComplete = shop.getCoins();
      expect(shop.pullGacha(rng: luckyRng), isNull);
      expect(shop.getCoins(), coinsAfterComplete);

      shop.resetCosmeticsForTest(coins: 0);
    });

    test('Multi-series recurring December Holiday & January New Year Gacha enforce monthly rotation, independent pity, and permanent keeps', () {
      final shop = Shop.instance;
      shop.resetCosmeticsForTest(coins: 2000);

      final beforeStart = DateTime.utc(2026, 12, 10, 23, 59);
      final duringDec2026 = DateTime.utc(2026, 12, 20, 12, 0);
      final dec31Evening = DateTime.utc(2026, 12, 31, 19, 0);
      final jan1Start2027 = DateTime.utc(2027, 1, 1, 0, 0);
      final duringJan2027 = DateTime.utc(2027, 1, 15, 12, 0);
      final feb1AfterJan = DateTime.utc(2027, 2, 1, 0, 0);
      final nextDec2027 = DateTime.utc(2027, 12, 1, 0, 0);
      final nextJan2028 = DateTime.utc(2028, 1, 1, 0, 0);

      final holiday = Shop.getGachaSeriesById(Shop.holidayGachaSeriesId)!;
      final newYear = Shop.getGachaSeriesById(Shop.newYearGachaSeriesId)!;

      // Winter Holiday ends at end of December (Jan 1 00:00 UTC) and recurs every December!
      expect(holiday.isLimitedTime, isTrue);
      expect(holiday.recurringMonth, 12);
      expect(holiday.isActiveAt(beforeStart), isFalse);
      expect(holiday.isActiveAt(duringDec2026), isTrue);
      expect(holiday.isActiveAt(dec31Evening), isTrue);
      expect(holiday.isActiveAt(jan1Start2027), isFalse);
      expect(holiday.isActiveAt(feb1AfterJan), isFalse);
      expect(holiday.isActiveAt(nextDec2027), isTrue); // Saved for next December!
      expect(holiday.activeWindowEndAt(duringDec2026), DateTime.utc(2027, 1, 1));
      expect(holiday.activeWindowEndAt(nextDec2027), DateTime.utc(2028, 1, 1));
      expect(holiday.formatRemainingAt(duringDec2026), "11d left");
      expect(holiday.formatRemainingAt(DateTime.utc(2026, 12, 30, 12, 0)), "1d 12h left");
      expect(holiday.formatRemainingAt(dec31Evening), "5h left");
      expect(holiday.formatRemainingAt(jan1Start2027), "Ended");
      expect(holiday.nextWindowStartAt(jan1Start2027), DateTime.utc(2027, 12, 1));

      // New Year Capsule is prepared for January 2027 and recurs every January!
      expect(newYear.isLimitedTime, isTrue);
      expect(newYear.recurringMonth, 1);
      expect(newYear.isActiveAt(duringDec2026), isFalse);
      expect(newYear.isActiveAt(jan1Start2027), isTrue);
      expect(newYear.isActiveAt(duringJan2027), isTrue);
      expect(newYear.isActiveAt(feb1AfterJan), isFalse);
      expect(newYear.isActiveAt(nextDec2027), isFalse);
      expect(newYear.isActiveAt(nextJan2028), isTrue);
      expect(newYear.activeWindowEndAt(duringJan2027), DateTime.utc(2027, 2, 1));
      expect(newYear.formatRemainingAt(jan1Start2027), "31d left");
      expect(newYear.formatRemainingAt(feb1AfterJan), "Ended");
      expect(newYear.nextWindowStartAt(duringDec2026), DateTime.utc(2027, 1, 1));

      // Active series rotate seamlessly across months
      expect(
        shop.getActiveGachaSeries(now: beforeStart).map((s) => s.id),
        [Shop.defaultGachaSeriesId],
      );
      expect(
        shop.getActiveGachaSeries(now: duringDec2026).map((s) => s.id),
        [Shop.defaultGachaSeriesId, Shop.holidayGachaSeriesId],
      );
      expect(
        shop.getActiveGachaSeries(now: jan1Start2027).map((s) => s.id),
        [Shop.defaultGachaSeriesId, Shop.newYearGachaSeriesId],
      );
      expect(
        shop.getActiveGachaSeries(now: feb1AfterJan).map((s) => s.id),
        [Shop.defaultGachaSeriesId],
      );
      expect(
        shop.getActiveGachaSeries(now: nextDec2027).map((s) => s.id),
        [Shop.defaultGachaSeriesId, Shop.holidayGachaSeriesId],
      );
      expect(
        shop.getActiveGachaSeries(now: nextJan2028).map((s) => s.id),
        [Shop.defaultGachaSeriesId, Shop.newYearGachaSeriesId],
      );

      // Pulling limited-time series outside its active month returns null and spends 0 coins
      final unlucky = _FixedDoubleRandom(0.999);
      expect(
        shop.pullGacha(
          seriesId: Shop.holidayGachaSeriesId,
          rng: unlucky,
          now: beforeStart,
        ),
        isNull,
      );
      expect(
        shop.pullGacha(
          seriesId: Shop.newYearGachaSeriesId,
          rng: unlucky,
          now: duringDec2026,
        ),
        isNull,
      );
      expect(shop.getCoins(), 2000);

      // Pull 4 misses on Holiday -> Holiday pity = 4, Classic pity stays 0!
      for (int i = 0; i < 4; i++) {
        final r = shop.pullGacha(
          seriesId: Shop.holidayGachaSeriesId,
          rng: unlucky,
          now: duringDec2026,
        );
        expect(r, isNotNull);
        expect(r!.seriesId, Shop.holidayGachaSeriesId);
        expect(r.outcome, isNot(GachaPullOutcome.newAnimal));
      }
      expect(shop.getGachaPity(seriesId: Shop.holidayGachaSeriesId), 4);
      expect(shop.getGachaPity(seriesId: Shop.defaultGachaSeriesId), 0);

      // Pull 2 misses on Classic -> Classic pity = 2, Holiday stays 4!
      for (int i = 0; i < 2; i++) {
        shop.pullGacha(
          seriesId: Shop.defaultGachaSeriesId,
          rng: unlucky,
          now: duringDec2026,
        );
      }
      expect(shop.getGachaPity(seriesId: Shop.defaultGachaSeriesId), 2);
      expect(shop.getGachaPity(seriesId: Shop.holidayGachaSeriesId), 4);

      // Verify independent sync state payload tracks both series
      final syncState = shop.buildGachaSeriesStatePayload();
      expect(syncState[Shop.defaultGachaSeriesId], {"pity": 2, "totalPulls": 2});
      expect(syncState[Shop.holidayGachaSeriesId], {"pity": 4, "totalPulls": 4});

      // Pull 6 more on Holiday -> 10th pull triggers Holiday hard pity, unlocking a Holiday animal
      // and resetting ONLY Holiday pity to 0 while Classic remains at 2!
      GachaPullResult? lastHoliday;
      for (int i = 0; i < 6; i++) {
        lastHoliday = shop.pullGacha(
          seriesId: Shop.holidayGachaSeriesId,
          rng: unlucky,
          now: duringDec2026,
        );
      }
      expect(lastHoliday!.outcome, GachaPullOutcome.newAnimal);
      expect(lastHoliday.triggeredHardPity, isTrue);
      expect(lastHoliday.animal!.seriesId, Shop.holidayGachaSeriesId);
      expect(shop.getGachaPity(seriesId: Shop.holidayGachaSeriesId), 0);
      expect(shop.getGachaPity(seriesId: Shop.defaultGachaSeriesId), 2);

      // On Jan 1 2027: Holiday pulling is blocked (until next Dec), unlocked Holiday animal is kept forever,
      // AND New Year Capsule is now pullable with its own independent pity!
      final unlockedHolidayId = lastHoliday.animal!.id;
      expect(
        shop.pullGacha(
          seriesId: Shop.holidayGachaSeriesId,
          rng: _FixedDoubleRandom(0.01),
          now: jan1Start2027,
        ),
        isNull,
      );
      expect(shop.isUnlocked(unlockedHolidayId), isTrue);
      expect(shop.getUnlockedAvatars(), contains(unlockedHolidayId));

      final janPull = shop.pullGacha(
        seriesId: Shop.newYearGachaSeriesId,
        rng: _FixedDoubleRandom(0.01),
        now: jan1Start2027,
      );
      expect(janPull, isNotNull);
      expect(janPull!.outcome, GachaPullOutcome.newAnimal);
      expect(janPull.animal!.seriesId, Shop.newYearGachaSeriesId);
      expect(shop.isUnlocked(janPull.animal!.id), isTrue);

      // Next December (Dec 1, 2027): Holiday series automatically returns and is pullable again!
      final nextDecPull = shop.pullGacha(
        seriesId: Shop.holidayGachaSeriesId,
        rng: _FixedDoubleRandom(0.01),
        now: nextDec2027,
      );
      expect(nextDecPull, isNotNull);
      expect(nextDecPull!.outcome, GachaPullOutcome.newAnimal);
      expect(nextDecPull.animal!.seriesId, Shop.holidayGachaSeriesId);

      shop.resetCosmeticsForTest(coins: 0);
    });

    test('First-name sanitizer strips last names, rejects emails, and preserves Unicode', () {
      expect(Shop.sanitizeFirstName("Jeff Chan"), "Jeff");
      expect(Shop.sanitizeFirstName("  Alice   Smith  "), "Alice");
      expect(Shop.sanitizeFirstName("jeff@example.com"), "");
      expect(Shop.sanitizeFirstName("Player 1393"), "Player1393");
      expect(Shop.sanitizeFirstName("민수 김"), "민수");
      expect(Shop.sanitizeFirstName("Mary-Jane Watson"), "Mary-Jane");

      final shop = Shop.instance;
      expect(shop.getPlayerId().contains("@"), isFalse);
      expect(shop.setFirstName("Jeffrey Chan"), "Jeffrey");
      expect(shop.getDisplayName(), "Jeffrey");
      expect(shop.setFirstName("user@domain.com"), "Jeffrey");
    });

    test('Anonymous sync token normalization validates format and strips noise', () {
      expect(
        Shop.normalizeSyncToken("yut-4k9m-7p2x-8r5q-3n6w"),
        "YUT-4K9M-7P2X-8R5Q-3N6W",
      );
      expect(
        Shop.normalizeSyncToken("4K9M 7P2X 8R5Q 3N6W"),
        "YUT-4K9M-7P2X-8R5Q-3N6W",
      );
      // Rejects ambiguous 0/O/1/I and wrong lengths
      expect(Shop.normalizeSyncToken("YUT-0000-1111-OOOO-IIII"), "");
      expect(Shop.normalizeSyncToken("YUT-SHORT"), "");
      expect(Shop.normalizeSyncToken(""), "");
    });

    test('Profanity filter blocks slurs/profanity/leetspeak without Scunthorpe false positives', () {
      // Blocked: direct, leetspeak, stretched repeats, edge digits, Korean profanity
      for (final bad in [
        "fuck",
        "FUUUUCK",
        "f_u_c_k",
        "sh1t",
        "b1tch",
        "ass123",
        "dick99",
        "n1gg3r",
        "a55hole",
        "시발놈",
        "병신",
      ]) {
        expect(Shop.validateUsername(bad), isNotNull, reason: "Should block $bad");
        expect(Shop.sanitizeFirstName(bad), "", reason: "Should sanitize $bad to empty");
      }

      // Allowed: normal names & Scunthorpe edge cases
      for (final good in [
        "Jeff",
        "Cassidy",
        "Hancock",
        "Peacock",
        "Kitten",
        "Hello",
        "Michelle",
        "Dickens",
        "Assassin",
        "Fukuda",
        "Grape",
        "Spaghetti",
        "yut_pro",
        "Player1393",
        "민수",
      ]) {
        expect(Shop.validateUsername(good), isNull, reason: "Should allow $good");
        expect(Shop.sanitizeFirstName(good), good, reason: "Should preserve $good");
      }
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
      expect(find.text("Instant Match vs Online Bot"), findsNothing);
      expect(find.text("Play Online Bot (+5/+2 Coins)"), findsNothing);

      // Even after waiting 30s in search queue, no online bot offer appears
      final mm = tester
          .element(find.byType(MultiplayerHubDialog))
          .read<MatchmakingService>();
      mm.isSearching = true;
      mm.waitSeconds = 30;
      mm.statusMessage = "Searching for an opponent...";
      // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
      mm.notifyListeners();
      await tester.pump();
      expect(find.text("Play vs AI While Waiting"), findsOneWidget);
      expect(find.text("Play Online Bot (+5/+2 Coins)"), findsNothing);
      expect(find.textContaining("Online bot"), findsNothing);

      // Unmount cleanly so MatchmakingService disposes its presence timer
      await tester.pumpWidget(const SizedBox.shrink());
    });

    test('Online wins only increment for real PvP matches and never double-count async games',
        () async {
      final shop = Shop.instance;
      final onlineWinsBefore = shop.getOnlineWins();
      final onlineGamesBefore = shop.getOnlineGames();
      final aiWinsBefore = shop.getWins();

      // 1. Offline AI win increments AI wins only, never online wins
      final aiController = GameController(isComputerPlaying: true);
      aiController.configureOfflineSinglePlayer(
        difficulty: AiDifficulty.normal,
        targetPieces: 4,
      );
      aiController.players[0].pieces[0].location = 32;
      aiController.players[0].pieces[1].location = 32;
      aiController.players[0].pieces[2].location = 32;
      aiController.players[0].pieces[3].location = 0; // 1 step from finish
      aiController.board.rollArray[0] = 1;
      aiController.board.rollIndex = 1;
      aiController.selectPiece(3);
      await aiController.makeMove(32, forcedRollUsed: 1);

      expect(aiController.isGameOver, isTrue);
      expect(shop.getWins(), aiWinsBefore + 1);
      expect(shop.getOnlineWins(), onlineWinsBefore);
      expect(shop.getOnlineGames(), onlineGamesBefore);

      // 2. Real-time PvP multiplayer win increments online wins
      final mpController = GameController(isComputerPlaying: false);
      mpController.configureOnlineMatch(roomId: "TESTROOM", playerIndex: 0);
      mpController.syncMultiplayerState({
        "turn": 0,
        "p1Pieces": [32, 32, 32, 32],
        "p2Pieces": [-1, -1, -1, -1],
        "p1Values": [1, 1, 1, 1],
        "p2Values": [1, 1, 1, 1],
        "rollsLeft": [],
        "isGameOver": true,
        "winnerIndex": 0,
        "targetScore": 4,
      });

      expect(mpController.isGameOver, isTrue);
      expect(shop.getOnlineWins(), onlineWinsBefore + 1);
      expect(shop.getOnlineGames(), onlineGamesBefore + 1);

      // 3. Reopening a finished async PvP match only records the win once
      final myId = shop.getPlayerId();
      final finishedAsyncGame = {
        "code": "ASYNC99",
        "version": 8,
        "p1Id": myId,
        "p1Name": "Alice",
        "p2Id": "friend_2",
        "p2Name": "Bob",
        "targetScore": 4,
        "state": {
          "turn": 0,
          "p1Pieces": [32, 32, 32, 32],
          "p2Pieces": [1, -1, -1, -1],
          "p1Values": [1, 1, 1, 1],
          "p2Values": [1, 1, 1, 1],
          "rollsLeft": [],
          "isGameOver": true,
          "winnerIndex": 0,
          "targetScore": 4,
        },
      };
      final asyncController = GameController(isComputerPlaying: false);
      asyncController.configureAsyncMatch(finishedAsyncGame);
      expect(shop.getOnlineWins(), onlineWinsBefore + 2);
      expect(shop.getOnlineGames(), onlineGamesBefore + 2);
      expect(asyncController.lastAwardedCoins, 5);

      // Opening the same finished async match a second time must NOT increment again
      final coinsAfterFirstOpen = shop.getCoins();
      asyncController.configureAsyncMatch(finishedAsyncGame);
      expect(shop.getOnlineWins(), onlineWinsBefore + 2);
      expect(shop.getOnlineGames(), onlineGamesBefore + 2);
      expect(shop.getCoins(), coinsAfterFirstOpen);
      expect(asyncController.lastAwardedCoins, 0);

      // 4. Opponent leaving / disconnecting mid-match must NOT count as an online win or award coins
      final onlineLossesBefore = shop.getOnlineLosses();
      final coinsBeforeAbort = shop.getCoins();
      final leftController = GameController(isComputerPlaying: false);
      leftController.configureOnlineMatch(roomId: "LEFTROOM", playerIndex: 0);
      leftController.handleOpponentLeft();
      expect(leftController.isGameOver, isTrue);
      expect(leftController.endedWithoutCompletion, isTrue);
      expect(leftController.winnerIndex, isNull);
      expect(leftController.lastAwardedCoins, 0);
      expect(shop.getOnlineWins(), onlineWinsBefore + 2);
      expect(shop.getOnlineLosses(), onlineLossesBefore);
      expect(shop.getOnlineGames(), onlineGamesBefore + 2);
      expect(shop.getCoins(), coinsBeforeAbort);

      // 5. Turn timeout with incomplete board must NOT count as an online win
      final timeoutController = GameController(isComputerPlaying: false);
      timeoutController.configureOnlineMatch(roomId: "TIMEOUT1", playerIndex: 0);
      timeoutController.syncMultiplayerState({
        "turn": 1,
        "p1Pieces": [32, 5, -1, -1],
        "p2Pieces": [3, -1, -1, -1],
        "p1Values": [1, 1, 1, 1],
        "p2Values": [1, 1, 1, 1],
        "rollsLeft": [],
        "isGameOver": true,
        "winnerIndex": 0, // even if an older payload sets winnerIndex, score < targetScore!
        "endReason": "timeout",
        "targetScore": 4,
      });
      expect(timeoutController.isGameOver, isTrue);
      expect(timeoutController.endedWithoutCompletion, isTrue);
      expect(timeoutController.winnerIndex, isNull);
      expect(timeoutController.lastAwardedCoins, 0);
      expect(shop.getOnlineWins(), onlineWinsBefore + 2);
      expect(shop.getOnlineGames(), onlineGamesBefore + 2);
      expect(shop.getCoins(), coinsBeforeAbort);

      // 6. Resigned async match with incomplete board must NOT count as an online win
      final resignedAsync = GameController(isComputerPlaying: false);
      resignedAsync.configureAsyncMatch({
        "code": "RESIGN1",
        "version": 2,
        "p1Id": myId,
        "p1Name": "Alice",
        "p2Id": "friend_2",
        "p2Name": "Bob",
        "targetScore": 4,
        "state": {
          "turn": 1,
          "p1Pieces": [1, -1, -1, -1],
          "p2Pieces": [-1, -1, -1, -1],
          "p1Values": [1, 1, 1, 1],
          "p2Values": [1, 1, 1, 1],
          "rollsLeft": [],
          "isGameOver": true,
          "winnerIndex": -1,
          "endReason": "resigned",
          "targetScore": 4,
        },
      });
      expect(resignedAsync.isGameOver, isTrue);
      expect(resignedAsync.endedWithoutCompletion, isTrue);
      expect(shop.getOnlineWins(), onlineWinsBefore + 2);
      expect(shop.getOnlineGames(), onlineGamesBefore + 2);
      expect(shop.getCoins(), coinsBeforeAbort);

      // 7. Async match without a second player joined must NOT count as an online win
      final soloAsync = GameController(isComputerPlaying: false);
      soloAsync.configureAsyncMatch({
        "code": "SOLO01",
        "version": 2,
        "p1Id": myId,
        "p1Name": "Alice",
        "p2Id": null,
        "targetScore": 4,
        "state": {
          "turn": 0,
          "p1Pieces": [32, 32, 32, 32],
          "p2Pieces": [-1, -1, -1, -1],
          "p1Values": [1, 1, 1, 1],
          "p2Values": [1, 1, 1, 1],
          "rollsLeft": [],
          "isGameOver": true,
          "winnerIndex": 0,
          "targetScore": 4,
        },
      });
      expect(soloAsync.endedWithoutCompletion, isTrue);
      expect(shop.getOnlineWins(), onlineWinsBefore + 2);
      expect(shop.getOnlineGames(), onlineGamesBefore + 2);

      // 8. Completed Blitz (3-piece) private friend room DOES count as an online win
      final blitzController = GameController(isComputerPlaying: false);
      blitzController.configureOnlineMatch(
        roomId: "FRND33",
        playerIndex: 0,
        privateRoom: true,
        targetPieces: 3,
      );
      blitzController.syncMultiplayerState({
        "turn": 0,
        "p1Pieces": [32, 32, 32, -1],
        "p2Pieces": [4, -1, -1, -1],
        "p1Values": [1, 1, 1, 1],
        "p2Values": [1, 1, 1, 1],
        "rollsLeft": [],
        "isGameOver": true,
        "winnerIndex": 0,
        "endReason": "completed",
        "targetScore": 3,
      });
      expect(blitzController.endedWithoutCompletion, isFalse);
      expect(shop.getOnlineWins(), onlineWinsBefore + 3);
      expect(shop.getOnlineGames(), onlineGamesBefore + 3);
      expect(blitzController.lastAwardedCoins, 5);
    });

    testWidgets('GameScreen shows MATCH ENDED without coins or rematch when opponent leaves',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final controller = GameController(isComputerPlaying: false);
      controller.configureOnlineMatch(roomId: "LEAVE9", playerIndex: 0);
      controller.handleOpponentLeft();

      await tester.pumpWidget(
        MaterialApp(
          home: ChangeNotifierProvider.value(
            value: controller,
            child: const GameScreen(),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.text("MATCH ENDED"), findsOneWidget);
      expect(
        find.text("Opponent left the match. No online win counted."),
        findsOneWidget,
      );
      expect(find.textContaining("Coins Earned"), findsNothing);
      expect(find.text("REMATCH"), findsNothing);
      expect(find.text("QUIT"), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
    });
  });

  group('Piece Movement Paths & Smooth 60fps Finish Animations', () {
    test('Every board move produces adjacent, duplicate-free tile waypoints', () {
      final controller = GameController(isComputerPlaying: false);

      // Exact Yut board adjacency graph (forward, backward, shortcuts, finish)
      const Map<int, Set<int>> validEdges = {
        0: {1, 19, 28, 32},
        1: {0, 2},
        2: {1, 3},
        3: {2, 4},
        4: {3, 5},
        5: {4, 6, 20},
        6: {5, 7},
        7: {6, 8},
        8: {7, 9},
        9: {8, 10},
        10: {9, 11, 25},
        11: {10, 12},
        12: {11, 13},
        13: {12, 14},
        14: {13, 15},
        15: {14, 16, 24},
        16: {15, 17},
        17: {16, 18},
        18: {17, 19},
        19: {18, 0},
        20: {5, 21},
        21: {20, 22},
        22: {21, 23, 26, 27},
        23: {22, 24},
        24: {23, 15},
        25: {10, 26},
        26: {25, 22},
        27: {22, 28},
        28: {27, 0},
        32: {},
      };

      final starts = [-1, ...List.generate(29, (i) => i)];
      const rolls = [-1, 1, 2, 3, 4, 5];

      for (final start in starts) {
        for (final roll in rolls) {
          if (start == -1 && roll == -1) continue;
          final moves = Board.calculateLocation(roll, start);
          for (final move in moves) {
            final dest = move[0];
            if (dest == -1) continue;
            final waypoints = controller.calculateMoveWaypoints(start, dest, roll);

            expect(waypoints.length, greaterThanOrEqualTo(2),
                reason: 'start=$start roll=$roll dest=$dest -> $waypoints');
            expect(waypoints.first, start == -1 ? 0 : start,
                reason: 'start=$start roll=$roll dest=$dest -> $waypoints');
            expect(waypoints.last, dest,
                reason: 'start=$start roll=$roll dest=$dest -> $waypoints');

            for (int i = 0; i < waypoints.length - 1; i++) {
              final a = waypoints[i];
              final b = waypoints[i + 1];
              expect(
                validEdges[a]?.contains(b) ?? false,
                isTrue,
                reason: 'Invalid hop $a -> $b in $waypoints (start=$start roll=$roll dest=$dest)',
              );
            }

            if (dest == 32) {
              // Finish moves must cross through Home tile (0) immediately before 32,
              // and never repeat 32!
              expect(waypoints.where((t) => t == 32).length, 1);
              expect(waypoints[waypoints.length - 2], 0);
            }
          }
        }
      }

      // Spot-check previously broken left-side & Back-Do paths
      expect(controller.calculateMoveWaypoints(11, 16, 5), [11, 12, 13, 14, 15, 16]);
      expect(controller.calculateMoveWaypoints(5, 4, -1), [5, 4]);
      expect(controller.calculateMoveWaypoints(-1, 3, 3), [0, 1, 2, 3]);
      expect(controller.calculateMoveWaypoints(19, 32, 4), [19, 0, 32]);
      expect(controller.calculateMoveWaypoints(0, 32, 5), [0, 32]);
    });

    testWidgets('GameScreen smoothly animates multi-tile left-edge hop via PieceMoveOverlay',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final controller = GameController(isComputerPlaying: false);
      controller.configureLocalTwoPlayer(
        player1Name: "Alice",
        player2Name: "Bob",
        targetPieces: 4,
        enableUndo: false,
      );
      controller.players[0].pieces[0].location = 11;
      controller.players[0].numPieces = 1;
      controller.board.rollArray = [5, 1, 0, 0, 0];
      controller.board.rollIndex = 2;
      controller.selectPiece(0, silent: true);

      await tester.pumpWidget(
        MaterialApp(
          home: ChangeNotifierProvider.value(
            value: controller,
            child: const GameScreen(),
          ),
        ),
      );
      await tester.pump();

      final moveFuture = controller.makeMove(16);
      await tester.pump();

      // Overlay should be active and hopping along all 5 intermediate tiles
      expect(find.byType(PieceMoveOverlay), findsOneWidget);
      expect(controller.activeMove, isNotNull);
      expect(controller.activeMove!.waypoints, [11, 12, 13, 14, 15, 16]);

      // Advance smoothly through multiple frames until animation completes (5 hops * 265ms = 1325ms)
      for (int i = 0; i < 16; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      await moveFuture;
      await tester.pump(const Duration(milliseconds: 450));

      expect(controller.activeMove, isNull);
      expect(controller.players[0].pieces[0].location, 16);
      expect(find.byType(PieceMoveOverlay), findsNothing);

      await tester.pumpWidget(const SizedBox.shrink());
    });

    for (final vp in const [Size(320, 568), Size(390, 844), Size(1280, 800)]) {
      testWidgets(
          'Finish animation crosses cleanly into Finish Gate with +2 GOAL! callout at $vp',
          (WidgetTester tester) async {
        tester.view.physicalSize = vp;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final controller = GameController(isComputerPlaying: false);
        controller.setFastMode(false);
        controller.configureLocalTwoPlayer(
          player1Name: "Alice",
          player2Name: "Bob",
          targetPieces: 4,
          enableUndo: false,
        );
        // Stacked piece (value 2) at tile 18 rolling 4 -> hops 18->19->0->Finish!
        controller.players[0].pieces[0].location = 18;
        controller.players[0].pieces[0].addValue(1); // stackValue = 2
        controller.players[0].numPieces = 2;
        controller.board.rollArray = [4, 2, 0, 0, 0];
        controller.board.rollIndex = 2;
        controller.selectPiece(0, silent: true);

        await tester.pumpWidget(
          MaterialApp(
            home: ChangeNotifierProvider.value(
              value: controller,
              child: const GameScreen(),
            ),
          ),
        );
        await tester.pump();

        final moveFuture = controller.makeMove(32);
        await tester.pump();

        expect(find.byType(PieceMoveOverlay), findsOneWidget);
        expect(controller.activeMove!.isFinishing, isTrue);
        expect(controller.activeMove!.waypoints, [18, 19, 0, 32]);

        // Advance into the finish gate celebration phase (2 hops ~590ms + ~320ms into finish)
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pump(const Duration(milliseconds: 320));

        // Goal celebration badge must be visible and cleanly inside viewport bounds
        expect(find.text("+2 GOAL!"), findsOneWidget);
        final badgeRect = tester.getRect(find.text("+2 GOAL!"));
        expect(badgeRect.left, greaterThanOrEqualTo(0));
        expect(badgeRect.right, lessThanOrEqualTo(vp.width));
        expect(badgeRect.top, greaterThanOrEqualTo(0));
        expect(badgeRect.bottom, lessThanOrEqualTo(vp.height));

        // Advance to completion
        for (int i = 0; i < 10; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        await moveFuture;
        await tester.pump(const Duration(milliseconds: 400));

        expect(controller.activeMove, isNull);
        expect(controller.players[0].pieces[0].location, 32);
        expect(controller.players[0].score, 2);

        await tester.pumpWidget(const SizedBox.shrink());
      });
    }

    testWidgets('Direct finish from Home tile (0 -> 32) animates smoothly and increments score',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final controller = GameController(isComputerPlaying: false);
      controller.setFastMode(false);
      controller.configureLocalTwoPlayer(
        player1Name: "Alice",
        player2Name: "Bob",
        targetPieces: 4,
        enableUndo: false,
      );
      controller.players[0].pieces[0].location = 0;
      controller.players[0].numPieces = 1;
      controller.board.rollArray = [1, 2, 0, 0, 0];
      controller.board.rollIndex = 2;
      controller.selectPiece(0, silent: true);

      await tester.pumpWidget(
        MaterialApp(
          home: ChangeNotifierProvider.value(
            value: controller,
            child: const GameScreen(),
          ),
        ),
      );
      await tester.pump();

      final moveFuture = controller.makeMove(32);
      await tester.pump();

      expect(find.byType(PieceMoveOverlay), findsOneWidget);
      expect(controller.activeMove!.waypoints, [0, 32]);
      expect(controller.activeMove!.hopCount, 0);

      // Advance into finish gate celebration phase (880ms total)
      await tester.pump(const Duration(milliseconds: 320));
      expect(find.text("+1 GOAL!"), findsOneWidget);

      for (int i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      await moveFuture;
      await tester.pump(const Duration(milliseconds: 400));

      expect(controller.activeMove, isNull);
      expect(controller.players[0].pieces[0].location, 32);
      expect(controller.players[0].score, 1);

      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('GameScreen renders equipped custom board background and ambient particles',
        (WidgetTester tester) async {
      final shop = Shop.instance;
      shop.resetCosmeticsForTest(coins: 500);
      expect(shop.purchaseBackground("sakura_garden"), isTrue);

      final controller = GameController(isComputerPlaying: true);
      await tester.pumpWidget(
        MaterialApp(
          home: ChangeNotifierProvider.value(
            value: controller,
            child: const GameScreen(),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));

      expect(
        find.byWidgetPredicate(
          (w) =>
              w is Image &&
              w.image is AssetImage &&
              (w.image as AssetImage).assetName ==
                  "assets/images/bg_sakura_garden.jpg",
        ),
        findsOneWidget,
      );
      expect(find.byType(AmbientBoardParticles), findsOneWidget);

      shop.resetCosmeticsForTest(coins: 0);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('Animal splash art preview supports pose switching, buying, equipping, and landscape layout',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(667, 375); // Landscape phone stress test
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final shop = Shop.instance;
      shop.resetCosmeticsForTest(coins: 100);

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (ctx) => Scaffold(
              body: Column(
                children: [
                  ElevatedButton(
                    onPressed: () => showAnimalSplashPreviewDialog(
                      ctx,
                      animalId: "Rabbit",
                    ),
                    child: const Text("OPEN_RABBIT"),
                  ),
                  ElevatedButton(
                    onPressed: () => showAnimalSplashPreviewDialog(
                      ctx,
                      animalId: "Hanbok-Tiger",
                    ),
                    child: const Text("OPEN_TIGER"),
                  ),
                ],
              ),
            ),
          ),
        ),
      );

      // 1. Open locked shop avatar (Rabbit, 35 coins) -> unlock & equip directly from splash preview!
      await tester.tap(find.text("OPEN_RABBIT"));
      await tester.pumpAndSettle();
      expect(find.text("Rabbit"), findsOneWidget);
      expect(find.text("SHOP AVATAR"), findsOneWidget);
      expect(find.text("LOCKED"), findsOneWidget);
      expect(find.text("UNLOCK FOR 35 COINS"), findsOneWidget);

      // Verify splash art image uses gaplessPlayback so first-time hop/pose swaps never flash blank
      final splashImg = tester.widget<Image>(
        find.byWidgetPredicate(
          (w) =>
              w is Image &&
              w.image is AssetImage &&
              (w.image as AssetImage).assetName ==
                  shop.getImagePath("Rabbit", 1),
        ),
      );
      expect(splashImg.gaplessPlayback, isTrue);

      // Switch stack poses (1×–4×; Goal preview omitted)
      expect(find.text("Goal"), findsNothing);
      await tester.tap(find.text("2×"));
      await tester.pumpAndSettle();
      await tester.tap(find.text("4×"));
      await tester.pumpAndSettle();
      await tester.tap(find.text("1×"));
      await tester.pumpAndSettle();

      // Buy Rabbit from splash preview -> switches to EQUIP P1 / EQUIP P2
      await tester.ensureVisible(find.text("UNLOCK FOR 35 COINS"));
      await tester.tap(find.text("UNLOCK FOR 35 COINS"));
      await tester.pumpAndSettle();
      expect(shop.isUnlocked("Rabbit"), isTrue);
      expect(shop.getCoins(), 65);
      expect(find.text("OWNED"), findsOneWidget);
      expect(find.text("EQUIP P1"), findsOneWidget);

      await tester.ensureVisible(find.text("EQUIP P1"));
      await tester.tap(find.text("EQUIP P1"));
      await tester.pumpAndSettle();
      expect(shop.getSelectedAnimals()[0], "Rabbit");
      expect(find.text("P1 ACTIVE"), findsOneWidget);

      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();

      // 2. Open prepared January New Year gacha animal -> shows full splash art & seasonal info
      await tester.tap(find.text("OPEN_TIGER"));
      await tester.pumpAndSettle();
      expect(find.text("Hanbok Tiger"), findsOneWidget);
      expect(find.text("EPIC"), findsOneWidget);
      expect(find.text("LIMITED NEW YEAR"), findsOneWidget);
      expect(
        find.text("Playful Korean tiger cub dressed in festive New Year silk"),
        findsOneWidget,
      );

      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();

      shop.resetCosmeticsForTest(coins: 0);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('Board background preview shows live particles, view toggle, unlock/equip, and landscape layout',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(667, 375);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final shop = Shop.instance;
      shop.resetCosmeticsForTest(coins: 200);
      final sakura = Shop.getBackgroundById("sakura_garden");

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (ctx) => Scaffold(
              body: ElevatedButton(
                onPressed: () => showBoardPreviewDialog(
                  ctx,
                  background: sakura,
                ),
                child: const Text("OPEN_BOARD"),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text("OPEN_BOARD"));
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text("Sakura Garden"), findsOneWidget);
      expect(find.text("SAKURA PETALS"), findsOneWidget);
      expect(find.text("Board View"), findsOneWidget);
      expect(find.text("Clean Art"), findsOneWidget);
      expect(find.byType(AmbientBoardParticles), findsOneWidget);

      // Toggle Clean Art and back to Board View
      await tester.ensureVisible(find.text("Clean Art"));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tap(find.text("Clean Art"));
      await tester.pump(const Duration(milliseconds: 250));
      await tester.tap(find.text("Board View"));
      await tester.pump(const Duration(milliseconds: 250));

      // Unlock Sakura Garden (120 coins) right from the preview modal -> auto-equips!
      await tester.ensureVisible(find.text("UNLOCK FOR 120 COINS"));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tap(find.text("UNLOCK FOR 120 COINS"));
      await tester.pump(const Duration(milliseconds: 200));
      expect(shop.isBackgroundUnlocked("sakura_garden"), isTrue);
      expect(shop.getSelectedBackgroundId(), "sakura_garden");
      expect(shop.getCoins(), 80);
      expect(find.text("EQUIPPED ON GAME BOARD"), findsOneWidget);

      // Pinned close button stays reachable even when scrolled down
      await tester.tap(find.byIcon(Icons.close));
      await tester.pump(const Duration(milliseconds: 250));

      shop.resetCosmeticsForTest(coins: 0);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets(
        'Game Over panel displays clickable Word Frog and Cat Crew promo links with bundled icons',
        (WidgetTester tester) async {
      // Verify bundled mascot assets & canonical URLs
      await rootBundle.load(kWordFrogIconAsset);
      expect(kWordFrogUrl, 'https://wordfrog.superjeffc.com');
      await rootBundle.load(kCatCrewIconAsset);
      expect(kCatCrewUrl, 'https://catcrew.superjeffc.com');

      bool wordFrogTapped = false;
      bool catCrewTapped = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 360),
                child: MoreGamesPromoSection(
                  onWordFrogTap: () => wordFrogTapped = true,
                  onCatCrewTap: () => catCrewTapped = true,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text("MORE GAMES BY JEFF"), findsOneWidget);
      expect(find.text("Play Word Frog"), findsOneWidget);
      expect(find.text("Daily word-guessing puzzle"), findsOneWidget);
      expect(find.text("Play Cat Crew"), findsOneWidget);
      expect(find.text("Solo & co-op cat platformer"), findsOneWidget);

      await tester.tap(find.byType(WordFrogPromoCard));
      await tester.pump();
      expect(wordFrogTapped, isTrue);

      await tester.tap(find.byType(CatCrewPromoCard));
      await tester.pump();
      expect(catCrewTapped, isTrue);

      // Verify MoreGamesPromoSection with both cards appears in GameScreen's Game Over overlay (offline vs AI)
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final controller = GameController(isComputerPlaying: true);
      controller.isGameOver = true;
      controller.winnerIndex = 0;
      controller.lastAwardedCoins = 3;

      await tester.pumpWidget(
        MaterialApp(
          home: ChangeNotifierProvider.value(
            value: controller,
            child: const GameScreen(),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.text("GAME OVER"), findsOneWidget);
      expect(find.text("PLAY AGAIN"), findsOneWidget);
      expect(find.byType(MoreGamesPromoSection), findsOneWidget);
      expect(find.byType(WordFrogPromoCard), findsOneWidget);
      expect(find.byType(CatCrewPromoCard), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
    });
  });
}

class _FixedDoubleRandom implements Random {
  final double fixed;
  _FixedDoubleRandom(this.fixed);

  @override
  double nextDouble() => fixed;

  @override
  int nextInt(int max) => 0;

  @override
  bool nextBool() => false;
}
