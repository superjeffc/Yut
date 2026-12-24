import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yut_flutter/domain/computer.dart';
import 'package:yut_flutter/domain/game_controller.dart';
import 'package:yut_flutter/domain/matchmaking_service.dart';
import 'package:yut_flutter/domain/shop.dart';
import 'package:yut_flutter/domain/sound_service.dart';
import 'package:yut_flutter/main.dart';
import 'package:yut_flutter/widgets/emote_bar.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    Shop.instance.setSfxEnabled(false);
    Shop.instance.setVoiceEnabled(true);
    Shop.instance.setVoiceLang('ko');
    Shop.instance.setFastMode(true);
    SoundService.instance.resetVoiceStateForTest();
  });

  tearDown(() {
    SoundService.instance.resetVoiceStateForTest();
    Shop.instance.setVoiceEnabled(true);
    Shop.instance.setVoiceLang('ko');
    Shop.instance.setFastMode(false);
  });

  group('Shop Voice Preferences Persistence', () {
    test('defaults and persists voice_enabled and voice_lang safely', () async {
      SharedPreferences.setMockInitialValues({});
      await Shop.instance.initializeShop();

      // Default values
      expect(Shop.instance.getVoiceEnabled(), isTrue);
      expect(Shop.instance.getVoiceLang(), 'ko');

      // Toggle voice enabled
      Shop.instance.setVoiceEnabled(false);
      expect(Shop.instance.getVoiceEnabled(), isFalse);
      Shop.instance.setVoiceEnabled(true);
      expect(Shop.instance.getVoiceEnabled(), isTrue);

      // Switch language & verify fallback on invalid value
      Shop.instance.setVoiceLang('en');
      expect(Shop.instance.getVoiceLang(), 'en');
      Shop.instance.setVoiceLang('fr');
      expect(Shop.instance.getVoiceLang(), 'ko');

      // Confirm values were written to underlying SharedPreferences when initialized
      final prefs = await SharedPreferences.getInstance();
      Shop.instance.setVoiceEnabled(false);
      Shop.instance.setVoiceLang('en');
      expect(prefs.getBool('voice_enabled'), isFalse);
      expect(prefs.getString('voice_lang'), 'en');
    });
  });

  group('SoundService Voice Clip Mapping & Safe Playback', () {
    test('maps all 6 stick rolls, 5 events, and 6 emote IDs accurately', () {
      expect(SoundService.rollVoiceClip(1), 'roll_do');
      expect(SoundService.rollVoiceClip(2), 'roll_gae');
      expect(SoundService.rollVoiceClip(3), 'roll_geol');
      expect(SoundService.rollVoiceClip(4), 'roll_yut');
      expect(SoundService.rollVoiceClip(5), 'roll_mo');
      expect(SoundService.rollVoiceClip(-1), 'roll_backdo');
      expect(SoundService.rollVoiceClip(0), isNull);
      expect(SoundService.rollVoiceClip(99), isNull);

      expect(SoundService.eventVoiceClip('capture'), 'event_capture');
      expect(SoundService.eventVoiceClip('stack'), 'event_stack');
      expect(SoundService.eventVoiceClip('finish'), 'event_finish');
      expect(SoundService.eventVoiceClip('win'), 'event_win');
      expect(SoundService.eventVoiceClip('lose'), 'event_lose');
      expect(SoundService.eventVoiceClip('unknown'), isNull);

      // Every quick emote in emote_bar.dart must have a valid voice clip mapping
      expect(kYutEmotes.length, 6);
      for (final emote in kYutEmotes) {
        final clipId = SoundService.emoteVoiceClip(emote.id);
        expect(clipId, 'emote_${emote.id}');
        expect(SoundService.validVoiceClipIds.contains(clipId), isTrue);
      }
      expect(SoundService.emoteVoiceClip('nonexistent'), isNull);

      expect(
        SoundService.voiceAssetPath('ko', 'roll_yut'),
        'audio/voices/ko/roll_yut.mp3',
      );
      expect(
        SoundService.voiceAssetPath('en', 'emote_gg'),
        'audio/voices/en/emote_gg.mp3',
      );
      expect(
        SoundService.voiceAssetPath('invalid', 'roll_do'),
        'audio/voices/ko/roll_do.mp3',
      );
    });

    test('all 34 pre-generated voice MP3 assets exist on disk within size budget',
        () {
      int fileCount = 0;
      int totalBytes = 0;

      for (final lang in SoundService.supportedVoiceLangs) {
        for (final clipId in SoundService.validVoiceClipIds) {
          final assetRelPath = 'assets/${SoundService.voiceAssetPath(lang, clipId)}';
          final file = File(assetRelPath);
          expect(
            file.existsSync(),
            isTrue,
            reason: 'Missing voice asset: $assetRelPath',
          );
          final size = file.lengthSync();
          expect(
            size,
            greaterThan(1024),
            reason: 'Voice asset unexpectedly small ($size B): $assetRelPath',
          );
          fileCount++;
          totalBytes += size;
        }
      }

      expect(fileCount, 34);
      expect(
        totalBytes,
        lessThanOrEqualTo(500 * 1024),
        reason: 'Total voice pack size ($totalBytes B) exceeded 500 KB budget',
      );
    });

    test('respects voice toggle, emote 1.2s cooldown, and safe no-op in tests', () {
      final played = <String>[];
      int stopCount = 0;
      DateTime fakeNow = DateTime(2026, 12, 24, 12, 0, 0);

      SoundService.instance.clock = () => fakeNow;
      SoundService.instance.debugVoicePlaybackObserver = (lang, clip) {
        played.add('$lang/$clip');
      };
      SoundService.instance.debugVoiceStopObserver = () => stopCount++;

      // Normal playback uses current Shop voice lang
      Shop.instance.setVoiceLang('ko');
      SoundService.instance.playVoice('roll_yut');
      expect(played, ['ko/roll_yut']);

      // Disabled voice suppresses normal playback, but allows explicit preview
      Shop.instance.setVoiceEnabled(false);
      SoundService.instance.playVoice('roll_mo');
      expect(played, ['ko/roll_yut']);
      SoundService.instance.playVoice('roll_do', lang: 'en', ignoreToggle: true);
      expect(played, ['ko/roll_yut', 'en/roll_do']);

      // Re-enable and verify emote cooldown (~1.2s)
      Shop.instance.setVoiceEnabled(true);
      SoundService.instance.playEmoteVoice('nice_roll');
      expect(played.last, 'ko/emote_nice_roll');

      fakeNow = fakeNow.add(const Duration(milliseconds: 500));
      SoundService.instance.playEmoteVoice('nooo'); // suppressed by cooldown
      expect(played.length, 3);

      fakeNow = fakeNow.add(const Duration(milliseconds: 800)); // 1300ms total
      SoundService.instance.playEmoteVoice('nooo');
      expect(played.last, 'ko/emote_nooo');

      // Unknown clip is safely ignored; stopVoice never throws
      SoundService.instance.playVoice('not_a_real_clip');
      expect(played.length, 4);
      SoundService.instance.stopVoice();
      expect(stopCount, 1);
    });
  });

  group('GameController Voice Integration', () {
    test('triggers roll, emote, capture, stack, finish, and prioritizes win over finish', () async {
      final played = <String>[];
      DateTime fakeNow = DateTime(2026, 12, 24, 12, 0, 0);
      SoundService.instance.clock = () => fakeNow;
      SoundService.instance.debugVoicePlaybackObserver = (lang, clip) {
        played.add('$lang/$clip');
      };

      final controller = GameController(isComputerPlaying: false);
      controller.configureLocalTwoPlayer(
        player1Name: 'Alice',
        player2Name: 'Bob',
        targetPieces: 4,
        enableUndo: false,
      );

      // 1. Remote opponent roll landing plays roll callout once on showResult=true
      controller.setOpponentRollVisual(
        inProgress: true,
        showResult: false,
        rollValue: 4,
      );
      expect(played, isEmpty);
      controller.setOpponentRollVisual(inProgress: true, showResult: true);
      expect(played, ['ko/roll_yut']);
      // Duplicate showResult=true call should not double-play
      controller.setOpponentRollVisual(inProgress: true, showResult: true);
      expect(played, ['ko/roll_yut']);
      controller.setOpponentRollVisual(inProgress: false, showResult: false);

      // 2. Emote plays voiced emote clip
      controller.showEmote(0, 'lets_go');
      expect(played.last, 'ko/emote_lets_go');

      // 3. Capture move plays event_capture
      played.clear();
      controller.players[0].pieces[0].location = 1;
      controller.players[0].numPieces = 1;
      controller.players[1].pieces[0].location = 3;
      controller.players[1].numPieces = 1;
      controller.board.rollArray = [2, 0, 0, 0, 0];
      controller.board.rollIndex = 1;
      controller.selectPiece(0, silent: true);
      await controller.makeMove(3);
      expect(played, ['ko/event_capture']);

      // 4. Stack move plays event_stack
      played.clear();
      controller.players[0].pieces[1].location = 5;
      controller.players[0].numPieces = 2;
      controller.board.rollArray = [2, 0, 0, 0, 0];
      controller.board.rollIndex = 1;
      controller.selectPiece(0, silent: true);
      await controller.makeMove(5);
      expect(played, ['ko/event_stack']);

      // 5. Non-winning finish move plays event_finish
      played.clear();
      controller.turn = 0;
      controller.board.playerTurn = 0;
      controller.players[0].pieces[0].location = 0; // value = 2 (stacked)
      controller.board.rollArray = [1, 0, 0, 0, 0];
      controller.board.rollIndex = 1;
      controller.selectPiece(0, silent: true);
      await controller.makeMove(32);
      expect(controller.isGameOver, isFalse);
      expect(played, ['ko/event_finish']);

      // 6. Winning finish move plays ONLY event_win (no double-trigger with event_finish!)
      played.clear();
      controller.turn = 0;
      controller.board.playerTurn = 0;
      controller.players[0].pieces[2].location = 0;
      controller.players[0].pieces[2].addValue(1); // value = 2 -> total score becomes 4!
      controller.board.rollArray = [1, 0, 0, 0, 0];
      controller.board.rollIndex = 1;
      controller.selectPiece(2, silent: true);
      await controller.makeMove(32);
      expect(controller.isGameOver, isTrue);
      expect(played, ['ko/event_win']);

      controller.dispose();
    });

    test('remote opponent winning finish plays only event_lose (not finish + lose)', () async {
      final played = <String>[];
      SoundService.instance.debugVoicePlaybackObserver = (lang, clip) {
        played.add('$lang/$clip');
      };

      final controller = GameController(isComputerPlaying: false);
      controller.configureOnlineMatch(
        roomId: 'TEST01',
        playerIndex: 0,
        targetPieces: 4,
      );
      controller.players[1].pieces[0].location = 32;
      controller.players[1].pieces[1].location = 32;
      controller.players[1].pieces[2].location = 32;
      controller.players[1].pieces[3].location = 0;
      controller.recalculatePlayerStats();

      final winningState = <String, dynamic>{
        'turn': 1,
        'p1Pieces': [-1, -1, -1, -1],
        'p2Pieces': [32, 32, 32, 32],
        'p1Values': [1, 1, 1, 1],
        'p2Values': [1, 1, 1, 1],
        'rollsLeft': <String>[],
        'canRoll': false,
        'isGameOver': true,
        'targetScore': 4,
        'lastMove': {
          'seq': 1,
          'playerIndex': 1,
          'pieceIdx': 3,
          'fromLoc': 0,
          'toLoc': 32,
          'rollUsed': 'Do',
          'isCapture': false,
          'isStack': false,
          'isGameOver': true,
        },
      };

      await controller.animateOpponentMoveFromState(winningState);
      controller.syncMultiplayerState(winningState);

      expect(controller.isGameOver, isTrue);
      expect(played, ['ko/event_lose']);
      controller.dispose();
    });

    test('AI defeat plays event_lose without double-triggering event_finish', () async {
      final played = <String>[];
      SoundService.instance.debugVoicePlaybackObserver = (lang, clip) {
        played.add('$lang/$clip');
      };

      final controller = GameController(isComputerPlaying: true);
      controller.configureOfflineSinglePlayer(
        difficulty: AiDifficulty.normal,
        targetPieces: 3,
      );
      controller.turn = 1;
      controller.board.playerTurn = 1;
      controller.players[1].pieces[0].location = 32;
      controller.players[1].pieces[1].location = 32;
      controller.players[1].pieces[2].location = 0;
      controller.recalculatePlayerStats();
      controller.board.rollArray = [1, 0, 0, 0, 0];
      controller.board.rollIndex = 1;

      await controller.executeComputerMove();
      expect(controller.isGameOver, isTrue);
      expect(played, ['ko/event_lose']);
      controller.dispose();
    });
  });

  group('Options & Rules Pronunciation UI', () {
    testWidgets('Options dialog toggles voice and previews Korean/English packs',
        (WidgetTester tester) async {
      final played = <String>[];
      SoundService.instance.debugVoicePlaybackObserver = (lang, clip) {
        played.add('$lang/$clip');
      };

      tester.view.physicalSize = const Size(390, 844);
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

      await tester.tap(find.text('OPTIONS'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Voice Announcer'), findsOneWidget);
      expect(find.byKey(const ValueKey('voice_lang_ko')), findsOneWidget);
      expect(find.byKey(const ValueKey('voice_lang_en')), findsOneWidget);

      // Tap English -> persists 'en' and previews roll_yut in English
      await tester.tap(find.byKey(const ValueKey('voice_lang_en')));
      await tester.pump();
      expect(Shop.instance.getVoiceLang(), 'en');
      expect(played, ['en/roll_yut']);

      // Tap Korean -> persists 'ko' and previews roll_yut in Korean
      await tester.tap(find.byKey(const ValueKey('voice_lang_ko')));
      await tester.pump();
      expect(Shop.instance.getVoiceLang(), 'ko');
      expect(played, ['en/roll_yut', 'ko/roll_yut']);

      // Toggle Voice Announcer off -> persists false
      await tester.tap(find.text('Voice Announcer'));
      await tester.pump();
      expect(Shop.instance.getVoiceEnabled(), isFalse);

      await tester.tap(find.text('CLOSE'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('Rules dialog previews Korean pronunciation for all 6 rolls',
        (WidgetTester tester) async {
      final played = <String>[];
      SoundService.instance.debugVoicePlaybackObserver = (lang, clip) {
        played.add('$lang/$clip');
      };

      // Even if player prefers English and muted voice, Rules pronunciation guide plays Korean
      Shop.instance.setVoiceLang('en');
      Shop.instance.setVoiceEnabled(false);

      tester.view.physicalSize = const Size(390, 844);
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

      await tester.tap(find.text('RULES'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      final expectedClips = [
        'roll_do',
        'roll_gae',
        'roll_geol',
        'roll_yut',
        'roll_mo',
        'roll_backdo',
      ];

      final scrollable = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(Scrollable),
      );

      for (final clipId in expectedClips) {
        final keyFinder = find.byKey(ValueKey('rules_pronounce_$clipId'));
        await tester.scrollUntilVisible(
          keyFinder,
          120,
          scrollable: scrollable,
        );
        await tester.pump(const Duration(milliseconds: 100));
        await tester.tap(keyFinder);
        await tester.pump();
      }

      expect(
        played,
        expectedClips.map((c) => 'ko/$c').toList(),
      );

      await tester.tap(find.text('GOT IT'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpWidget(const SizedBox.shrink());
    });
  });
}
