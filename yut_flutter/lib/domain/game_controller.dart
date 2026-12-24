import 'dart:async';
import 'package:flutter/foundation.dart';
import 'board.dart';
import 'piece.dart';
import 'player.dart';
import 'computer.dart';
import 'shop.dart';
import 'sound_service.dart';

class MovePreviewInfo {
  final int dest;
  final int rollUsed;
  final bool willCapture;
  final bool willStack;
  final bool isShortcut;
  final bool isFinish;
  final List<int> pathTiles;

  const MovePreviewInfo({
    required this.dest,
    required this.rollUsed,
    required this.willCapture,
    required this.willStack,
    required this.isShortcut,
    required this.isFinish,
    required this.pathTiles,
  });
}

/// Immutable description of a piece move being animated continuously at 60fps
/// by [PieceMoveOverlay].
class ActivePieceMove {
  final int moveId;
  final int playerIndex;
  final int pieceIndex;
  final int stackValue;
  final List<int> waypoints;
  final bool isEnteringFromOffBoard;
  final bool isFinishing;
  final bool isBackDo;
  final bool isCapture;
  final bool isStack;
  final int enterDurationMs;
  final int stepDurationMs;
  final int finishDurationMs;

  /// Set to true by the visual animation host once it plays the finish fanfare
  /// mid-crossing so [GameController] does not double-play it on completion.
  bool finishSfxPlayed = false;

  ActivePieceMove({
    required this.moveId,
    required this.playerIndex,
    required this.pieceIndex,
    required this.stackValue,
    required this.waypoints,
    required this.isEnteringFromOffBoard,
    required this.isFinishing,
    required this.isBackDo,
    required this.isCapture,
    required this.isStack,
    required this.enterDurationMs,
    required this.stepDurationMs,
    required this.finishDurationMs,
  });

  /// All on-board tile waypoints (excludes sentinel 32).
  List<int> get boardWaypoints =>
      waypoints.where((t) => t >= 0 && t <= 28).toList(growable: false);

  /// Number of tile-to-tile hops along the board.
  int get hopCount {
    final count = boardWaypoints.length - 1;
    return count > 0 ? count : 0;
  }

  int get totalDurationMs {
    final enterMs = isEnteringFromOffBoard ? enterDurationMs : 0;
    final hopMs = hopCount * stepDurationMs;
    final finMs = isFinishing ? finishDurationMs : 0;
    final total = enterMs + hopMs + finMs;
    return total > 0 ? total : stepDurationMs;
  }
}

/// Non-blocking visual burst played on a board tile right when a piece lands.
class LandingEffect {
  final int id;
  final int tileIndex;
  final bool isCapture;
  final bool isStack;

  const LandingEffect({
    required this.id,
    required this.tileIndex,
    required this.isCapture,
    required this.isStack,
  });
}

class _GameSnapshot {
  final int turn;
  final List<int> rollArray;
  final int rollIndex;
  final List<int> p1Locs;
  final List<int> p1Vals;
  final List<int> p2Locs;
  final List<int> p2Vals;
  final String statusText;
  final String tipsText;

  _GameSnapshot({
    required this.turn,
    required this.rollArray,
    required this.rollIndex,
    required this.p1Locs,
    required this.p1Vals,
    required this.p2Locs,
    required this.p2Vals,
    required this.statusText,
    required this.tipsText,
  });
}

class GameController extends ChangeNotifier {
  late List<Player> players;
  late Board board;

  int turn = 0; // 0 = Player 1, 1 = Player 2 / Computer
  int get oppTurn => (turn + 1) % 2;

  bool isComputerPlaying = true;
  AiDifficulty aiDifficulty = AiDifficulty.normal;
  int targetScore = 4; // 4 (Standard) or 3 (Blitz)
  bool isFastMode = false;
  bool allowUndo = false;
  bool isGameOver = false;

  bool isRollInProgress = false;
  bool showLandedSticks = false;
  bool isMoveInProgress = false;
  int currentRollValue = 0;

  int? selectedPieceIndex; // 0-3 or -1 for off-board
  int? selectedRollSlotIndex; // Optional filter when tapping a roll slot
  int? animatingPieceIndex;
  int? animatingPlayerIndex;
  ActivePieceMove? activeMove;
  LandingEffect? activeLandingEffect;
  int _nextMoveId = 0;
  int _nextLandingEffectId = 0;
  int _animationHostCount = 0;
  Completer<void>? _moveAnimCompleter;

  List<List<int>> currentMoveSet = [];
  Set<int> highlightedTiles = {};
  Map<int, MovePreviewInfo> movePreviews = {};

  static const String appVersion = "4.9.0";

  String statusText = "Player 1's Turn";
  String tipsText = "Roll the sticks!";

  String p1Name = "Player 1";
  String p2Name = "Player 2";
  String? customP1Name;
  String? customP2Name;

  bool soundOn = true;

  // Real-time online multiplayer fields
  bool isMultiplayer = false;
  bool isPrivateRoom = false;
  bool waitingForOpponent = false;
  int myPlayerIndex = 0;
  String? multiplayerRoomId;
  Function(Map<String, dynamic>)? onSendMultiplayerAction;

  DateTime? turnDeadline;
  int turnDurationSec = 40;
  bool opponentReconnecting = false;
  int reconnectSecondsLeft = 0;
  bool myRematchRequested = false;
  bool opponentRematchRequested = false;
  bool opponentDeclinedRematch = false;
  int _lastAnimatedMoveSeq = 0;

  // Quick emotes
  String? p1Emote;
  String? p2Emote;
  Timer? _p1EmoteTimer;
  Timer? _p2EmoteTimer;

  // Async correspondence match fields
  bool isAsyncMatch = false;
  bool asyncHasOpponent = false;
  String? asyncCode;
  int asyncVersion = 1;
  bool asyncTurnSubmitted = false;
  String asyncLastSummary = "";
  Future<void> Function(Map<String, dynamic> state, String summary)?
      onSubmitAsyncTurn;
  final List<String> _asyncTurnEvents = [];

  // Undo history for local 2P
  final List<_GameSnapshot> _undoStack = [];
  bool get canUndo =>
      allowUndo &&
      !isMultiplayer &&
      !isComputerPlaying &&
      !isAsyncMatch &&
      !isRollInProgress &&
      !isMoveInProgress &&
      !isGameOver &&
      _undoStack.isNotEmpty;

  // Tap-to-skip roll animation completer
  Completer<void>? _rollSkipCompleter;
  int _sessionToken = 0;

  int? winnerIndex;
  bool endedWithoutCompletion = false;
  int lastAwardedCoins = 0;
  bool _hasRecordedResult = false;

  /// True only when an online PvP match finished cleanly with one player
  /// scoring all [targetScore] pieces (never for quits, disconnects, or timeouts).
  bool get isCompletedOnlineMatch {
    if (!isMultiplayer && !isAsyncMatch) return false;
    if (endedWithoutCompletion) return false;
    if (isAsyncMatch && !asyncHasOpponent) return false;
    return players[0].hasWon(targetScore: targetScore) ||
        players[1].hasWon(targetScore: targetScore);
  }

  GameController({required this.isComputerPlaying}) {
    board = Board();
    players = [Player(), Player()];
    isFastMode = Shop.instance.isFastMode();
    aiDifficulty = Shop.instance.getPreferredAiDifficulty();
    resetGame();
  }

  int _scaledMs(int baseMs) =>
      isFastMode ? (baseMs * 0.52).round() : baseMs;

  void setFastMode(bool fast) {
    isFastMode = fast;
    Shop.instance.setFastMode(fast);
    notifyListeners();
  }

  void skipRollAnimation() {
    if (_rollSkipCompleter != null && !_rollSkipCompleter!.isCompleted) {
      _rollSkipCompleter!.complete();
    }
  }

  Future<void> _cancellableDelay(int ms) async {
    final c = Completer<void>();
    _rollSkipCompleter = c;
    final timer = Timer(Duration(milliseconds: ms), () {
      if (!c.isCompleted) c.complete();
    });
    await c.future;
    timer.cancel();
    if (_rollSkipCompleter == c) _rollSkipCompleter = null;
  }

  void attachAnimationHost() {
    _animationHostCount++;
  }

  void detachAnimationHost() {
    if (_animationHostCount > 0) {
      _animationHostCount--;
    }
    if (_animationHostCount == 0 &&
        _moveAnimCompleter != null &&
        !_moveAnimCompleter!.isCompleted) {
      _moveAnimCompleter!.complete();
    }
  }

  void completeActiveMoveAnimation(int moveId) {
    if (activeMove?.moveId == moveId &&
        _moveAnimCompleter != null &&
        !_moveAnimCompleter!.isCompleted) {
      _moveAnimCompleter!.complete();
    }
  }

  void _cancelActiveMoveAnimation() {
    activeMove = null;
    activeLandingEffect = null;
    if (_moveAnimCompleter != null && !_moveAnimCompleter!.isCompleted) {
      _moveAnimCompleter!.complete();
    }
    _moveAnimCompleter = null;
  }

  ActivePieceMove _buildActiveMove({
    required int playerIndex,
    required int pieceIndex,
    required int stackValue,
    required int startLocation,
    required int dest,
    required int rollUsed,
    required bool isCapture,
    required bool isStack,
  }) {
    final waypoints = calculateMoveWaypoints(startLocation, dest, rollUsed);
    final bool isEntering = startLocation == -1;
    final bool isFinishing = dest == 32;
    final int hopCount =
        (waypoints.where((t) => t >= 0 && t <= 28).length - 1).clamp(0, 10);

    // Bouncy, readable hop cadence so every step clearly arcs, zooms, and
    // touches down on each tile (even in 2x Fast Mode).
    final int baseStepMs = hopCount <= 1
        ? 320
        : (hopCount == 2 ? 295 : (hopCount == 3 ? 280 : 265));
    final int stepMs = isFastMode ? (baseStepMs * 0.62).round() : baseStepMs;
    final int enterMs = isFastMode ? 85 : 140;
    final int finishMs = isFastMode ? 520 : 880;

    return ActivePieceMove(
      moveId: ++_nextMoveId,
      playerIndex: playerIndex,
      pieceIndex: pieceIndex,
      stackValue: stackValue,
      waypoints: waypoints,
      isEnteringFromOffBoard: isEntering,
      isFinishing: isFinishing,
      isBackDo: rollUsed == -1,
      isCapture: isCapture,
      isStack: isStack,
      enterDurationMs: enterMs,
      stepDurationMs: stepMs,
      finishDurationMs: finishMs,
    );
  }

  Future<void> _runMoveAnimation(ActivePieceMove move, int token) async {
    activeMove = move;
    final completer = Completer<void>();
    _moveAnimCompleter = completer;
    notifyListeners();

    if (_animationHostCount <= 0) {
      // Headless / unit-test fallback (no GameScreen mounted).
      await Future.delayed(Duration(milliseconds: isFastMode ? 10 : 25));
      if (!completer.isCompleted) completer.complete();
    } else {
      // Safety timeout only in case the visual widget is unexpectedly torn down.
      final safetyTimer = Timer(
        Duration(milliseconds: move.totalDurationMs + 1200),
        () {
          if (!completer.isCompleted) completer.complete();
        },
      );
      try {
        await completer.future;
      } finally {
        safetyTimer.cancel();
      }
    }

    if (_moveAnimCompleter == completer) {
      _moveAnimCompleter = null;
    }
    if (token == _sessionToken && activeMove?.moveId == move.moveId) {
      activeMove = null;
    }
  }

  void resetGame({int startingTurn = 0}) {
    _sessionToken++;
    _cancelActiveMoveAnimation();
    isGameOver = false;
    endedWithoutCompletion = false;
    winnerIndex = null;
    lastAwardedCoins = 0;
    _hasRecordedResult = false;
    isRollInProgress = false;
    showLandedSticks = false;
    isMoveInProgress = false;
    turn = startingTurn;
    selectedPieceIndex = null;
    selectedRollSlotIndex = null;
    animatingPieceIndex = null;
    animatingPlayerIndex = null;
    currentMoveSet = [];
    highlightedTiles.clear();
    movePreviews.clear();
    _undoStack.clear();
    _asyncTurnEvents.clear();
    asyncTurnSubmitted = false;
    myRematchRequested = false;
    opponentRematchRequested = false;
    opponentDeclinedRematch = false;
    opponentReconnecting = false;
    reconnectSecondsLeft = 0;
    _lastAnimatedMoveSeq = 0;
    turnDeadline = null;

    board.reset();
    board.playerTurn = startingTurn;
    players[0].reset();
    players[1].reset();

    if (!isMultiplayer && !isAsyncMatch) {
      if (isComputerPlaying) {
        p1Name = customP1Name?.trim().isNotEmpty == true
            ? customP1Name!.trim()
            : "Player 1";
        p2Name = "Computer (${aiDifficulty.label})";
      } else {
        p1Name = customP1Name?.trim().isNotEmpty == true
            ? customP1Name!.trim()
            : "Player 1";
        p2Name = customP2Name?.trim().isNotEmpty == true
            ? customP2Name!.trim()
            : "Player 2";
      }
    }

    if (isMultiplayer && waitingForOpponent) {
      statusText = "Waiting for opponent...";
      tipsText = "Share your room code to start!";
    } else if (isMultiplayer || isAsyncMatch) {
      statusText = turn == myPlayerIndex ? "Your Turn" : "Opponent's Turn";
      tipsText = turn == myPlayerIndex
          ? "Roll the sticks!"
          : "Waiting for opponent...";
    } else {
      statusText = turn == 0 ? "$p1Name's Turn" : "$p2Name's Turn";
      tipsText = "Roll the sticks!";
    }
    notifyListeners();
  }

  void configureOfflineSinglePlayer({
    required AiDifficulty difficulty,
    required int targetPieces,
    String? playerName,
  }) {
    isMultiplayer = false;
    isPrivateRoom = false;
    waitingForOpponent = false;
    isAsyncMatch = false;
    asyncHasOpponent = false;
    asyncCode = null;
    isComputerPlaying = true;
    allowUndo = false;
    aiDifficulty = difficulty;
    targetScore = targetPieces == 3 ? 3 : 4;
    customP1Name = playerName;
    resetGame();
  }

  void configureLocalTwoPlayer({
    required String player1Name,
    required String player2Name,
    required int targetPieces,
    required bool enableUndo,
  }) {
    isMultiplayer = false;
    isPrivateRoom = false;
    waitingForOpponent = false;
    isAsyncMatch = false;
    asyncHasOpponent = false;
    asyncCode = null;
    isComputerPlaying = false;
    allowUndo = enableUndo;
    targetScore = targetPieces == 3 ? 3 : 4;
    customP1Name = player1Name;
    customP2Name = player2Name;
    resetGame();
  }

  void configureOnlineMatch({
    required String roomId,
    required int playerIndex,
    bool privateRoom = false,
    int targetPieces = 4,
    bool startWaiting = false,
  }) {
    isMultiplayer = true;
    isPrivateRoom = privateRoom;
    waitingForOpponent = startWaiting;
    isAsyncMatch = false;
    asyncHasOpponent = false;
    asyncCode = null;
    isComputerPlaying = false;
    allowUndo = false;
    myPlayerIndex = playerIndex;
    multiplayerRoomId = roomId;
    targetScore = targetPieces == 3 ? 3 : 4;
    resetGame();
  }

  void configureAsyncMatch(Map<String, dynamic> gameData) {
    final shop = Shop.instance;
    final myId = shop.getPlayerId();
    isMultiplayer = false;
    isPrivateRoom = false;
    waitingForOpponent = false;
    isComputerPlaying = false;
    allowUndo = false;
    isAsyncMatch = true;
    asyncHasOpponent =
        (gameData["p2Id"] ?? "").toString().trim().isNotEmpty;

    asyncCode = (gameData["code"] ?? "").toString();
    asyncVersion = (gameData["version"] as num?)?.toInt() ?? 1;
    asyncLastSummary = (gameData["lastSummary"] ?? "").toString();
    targetScore = (gameData["targetScore"] as num?)?.toInt() ?? 4;

    p1Name = (gameData["p1Name"] ?? "Player 1").toString();
    p2Name = (gameData["p2Name"] ?? "Waiting for friend...").toString();
    myPlayerIndex = gameData["p1Id"] == myId ? 0 : 1;

    final p1Av = (gameData["p1Avatar"] ?? "Seal").toString();
    String p2Av = (gameData["p2Avatar"] ?? "Penguin").toString();
    if (p1Av.toLowerCase() == p2Av.toLowerCase()) {
      p2Av = p1Av.toLowerCase() == "penguin" ? "Seal" : "Penguin";
    }
    shop.changeAvatar(0, p1Av);
    shop.changeAvatar(1, p2Av);

    resetGame();
    final state = (gameData["state"] as Map<String, dynamic>?) ?? {};
    syncMultiplayerState(state, isAsync: true);
  }

  void toggleSound() {
    soundOn = !soundOn;
    notifyListeners();
  }

  void showEmote(int playerIndex, String emoteId) {
    SoundService.instance.play("emote");
    SoundService.instance.playEmoteVoice(emoteId);
    if (playerIndex == 0) {
      p1Emote = emoteId;
      _p1EmoteTimer?.cancel();
      _p1EmoteTimer = Timer(const Duration(seconds: 3), () {
        p1Emote = null;
        notifyListeners();
      });
    } else {
      p2Emote = emoteId;
      _p2EmoteTimer?.cancel();
      _p2EmoteTimer = Timer(const Duration(seconds: 3), () {
        p2Emote = null;
        notifyListeners();
      });
    }
    notifyListeners();
  }

  void setReconnectStatus(bool reconnecting, int secondsLeft) {
    opponentReconnecting = reconnecting;
    reconnectSecondsLeft = secondsLeft;
    notifyListeners();
  }

  void setWaitingForOpponentState({int? assignedIndex}) {
    if (assignedIndex != null) {
      myPlayerIndex = assignedIndex;
    }
    waitingForOpponent = true;
    statusText = "Waiting for opponent...";
    tipsText = "Share your room code to start!";
    notifyListeners();
  }

  void setMyRematchRequested() {
    myRematchRequested = true;
    notifyListeners();
  }

  void setOpponentRematchRequested() {
    opponentRematchRequested = true;
    notifyListeners();
  }

  void setOpponentDeclinedRematch() {
    opponentDeclinedRematch = true;
    notifyListeners();
  }

  void setOpponentRollVisual({
    required bool inProgress,
    required bool showResult,
    int? rollValue,
    String? status,
  }) {
    final bool justLanded = showResult && !showLandedSticks;
    if (rollValue != null) currentRollValue = rollValue;
    isRollInProgress = inProgress;
    showLandedSticks = showResult;
    if (status != null) statusText = status;
    if (justLanded) {
      SoundService.instance.playRollVoice(currentRollValue);
    }
    notifyListeners();
  }

  bool get isLocalHumanTurn {
    if (isGameOver || waitingForOpponent) return false;
    if (isComputerPlaying && turn == 1) return false;
    if ((isMultiplayer || isAsyncMatch) && turn != myPlayerIndex) return false;
    if (isAsyncMatch && asyncTurnSubmitted) return false;
    return true;
  }

  // ============================================================================
  // UNDO (Local 2P)
  // ============================================================================
  void _pushUndoSnapshot() {
    if (!allowUndo || isMultiplayer || isComputerPlaying || isAsyncMatch) return;
    _undoStack.add(
      _GameSnapshot(
        turn: turn,
        rollArray: List<int>.from(board.rollArray),
        rollIndex: board.rollIndex,
        p1Locs: players[0].pieces.map((p) => p.location).toList(),
        p1Vals: players[0].pieces.map((p) => p.value).toList(),
        p2Locs: players[1].pieces.map((p) => p.location).toList(),
        p2Vals: players[1].pieces.map((p) => p.value).toList(),
        statusText: statusText,
        tipsText: tipsText,
      ),
    );
    if (_undoStack.length > 20) {
      _undoStack.removeAt(0);
    }
  }

  void undoLastMove() {
    if (!canUndo) return;
    final snap = _undoStack.removeLast();
    turn = snap.turn;
    board.playerTurn = snap.turn;
    board.rollArray = List<int>.from(snap.rollArray);
    board.rollIndex = snap.rollIndex;
    for (int i = 0; i < 4; i++) {
      players[0].pieces[i].location = snap.p1Locs[i];
      players[0].pieces[i].resetValue();
      players[0].pieces[i].addValue(snap.p1Vals[i] - 1);
      players[1].pieces[i].location = snap.p2Locs[i];
      players[1].pieces[i].resetValue();
      players[1].pieces[i].addValue(snap.p2Vals[i] - 1);
    }
    recalculatePlayerStats();
    selectedPieceIndex = null;
    selectedRollSlotIndex = null;
    highlightedTiles.clear();
    movePreviews.clear();
    currentMoveSet.clear();
    statusText = snap.statusText;
    tipsText = "Move undone. Select a piece.";
    SoundService.instance.play("tap", haptic: true);
    notifyListeners();
  }

  // ============================================================================
  // ROLL STICKS (Two-stage tactile throw + landed sticks reveal + tap to skip)
  // ============================================================================
  Future<void> rollSticks() async {
    if (isRollInProgress || isMoveInProgress || isGameOver || waitingForOpponent) {
      return;
    }

    final int token = _sessionToken;
    int currentIndex = board.rollIndex;
    if (currentIndex >= 5) return;

    isRollInProgress = true;
    showLandedSticks = false;
    selectedPieceIndex = null;
    selectedRollSlotIndex = null;
    highlightedTiles.clear();
    movePreviews.clear();
    currentRollValue = board.throwSticks();

    statusText = "Throwing sticks...";
    tipsText = "Tap to skip";
    SoundService.instance.play("throw", haptic: true);
    notifyListeners();

    // Stage 1: Tumbling sticks animation
    await _cancellableDelay(_scaledMs(680));
    if (token != _sessionToken) return;

    // Stage 2: Landed 4-stick reveal with Korean + English callout!
    showLandedSticks = true;
    if (currentRollValue == 4 || currentRollValue == 5) {
      SoundService.instance.play("bonus", haptic: true, heavyHaptic: true);
    } else if (currentRollValue == -1) {
      SoundService.instance.play("backdo", haptic: true);
    } else {
      SoundService.instance.play("land", haptic: true);
    }
    SoundService.instance.playRollVoice(currentRollValue);
    notifyListeners();

    await _cancellableDelay(_scaledMs(560));
    if (token != _sessionToken) return;

    board.addRoll(currentRollValue);
    isRollInProgress = false;
    showLandedSticks = false;

    if (isAsyncMatch) {
      _asyncTurnEvents.add("rolled ${getRollName(currentRollValue)}");
    }

    // Quest progress for local human rolling Yut or Mo
    if ((currentRollValue == 4 || currentRollValue == 5) && isLocalHumanTurn) {
      Shop.instance.recordQuestProgress("bonus_rolls");
    }

    if (isMultiplayer &&
        onSendMultiplayerAction != null &&
        turn == myPlayerIndex) {
      onSendMultiplayerAction!({
        "type": "ROLL_RESULT",
        "rollName": getRollName(currentRollValue),
      });
    }

    bool canRollAgain = false;
    bool isEndTurnImmediately = false;

    if ((currentRollValue == 4 || currentRollValue == 5) && currentIndex < 4) {
      canRollAgain = true;
    } else if (currentRollValue == -1 &&
        currentIndex == 0 &&
        players[turn].hasNoPiecesOnBoard()) {
      isEndTurnImmediately = true;
    }

    if (isEndTurnImmediately) {
      statusText = "Rolled Back-Do (-1) with no pieces on board!";
      tipsText = "Turn ends.";
      notifyListeners();

      if (isMultiplayer &&
          onSendMultiplayerAction != null &&
          turn == myPlayerIndex) {
        onSendMultiplayerAction!({
          "type": "MOVE",
          "pieceIdx": -1,
          "fromLoc": -1,
          "toLoc": -1,
          "p1Pieces": players[0].pieces.map((p) => p.location).toList(),
          "p2Pieces": players[1].pieces.map((p) => p.location).toList(),
          "p1Values": players[0].pieces.map((p) => p.value).toList(),
          "p2Values": players[1].pieces.map((p) => p.value).toList(),
          "rollUsed": "Back-Do",
          "nextTurn": oppTurn,
        });
      }

      await Future.delayed(Duration(milliseconds: _scaledMs(1100)));
      if (token != _sessionToken) return;
      await endTurn();
    } else if (canRollAgain) {
      statusText = "Rolled ${rollName(currentRollValue)}!";
      tipsText = "Roll again!";
      notifyListeners();

      if (turn == 1 && isComputerPlaying) {
        await Future.delayed(Duration(milliseconds: _scaledMs(650)));
        if (token != _sessionToken) return;
        rollSticks();
      }
    } else {
      statusText = "Rolled ${rollName(currentRollValue)}!";
      tipsText = "Select a piece to move.";
      notifyListeners();

      if (turn == 1 && isComputerPlaying) {
        await Future.delayed(Duration(milliseconds: _scaledMs(650)));
        if (token != _sessionToken) return;
        executeComputerMove();
      } else {
        _maybeAutoSelectSolePiece();
      }
    }
  }

  String rollName(int val) {
    switch (val) {
      case -1:
        return "Back-Do (-1)";
      case 1:
        return "Do (1)";
      case 2:
        return "Gae (2)";
      case 3:
        return "Geol (3)";
      case 4:
        return "Yut (4)";
      case 5:
        return "Mo (5)";
      default:
        return "";
    }
  }

  // ============================================================================
  // ROLL SLOT FILTER & AUTO-SELECT & MOVE PREVIEWS
  // ============================================================================
  void toggleRollFilter(int slotIndex) {
    if (!isLocalHumanTurn || isRollInProgress || isMoveInProgress) return;
    if (slotIndex < 0 || slotIndex >= board.rollArray.length) return;
    final rollVal = board.rollArray[slotIndex];
    if (rollVal == 0) return;

    SoundService.instance.play("tap");
    if (selectedRollSlotIndex == slotIndex) {
      selectedRollSlotIndex = null;
    } else {
      selectedRollSlotIndex = slotIndex;
    }

    if (selectedPieceIndex != null) {
      selectPiece(selectedPieceIndex!, silent: true);
    } else {
      _maybeAutoSelectSolePiece();
      notifyListeners();
    }
  }

  List<int> _activeRollsForSelection() {
    if (selectedRollSlotIndex != null &&
        selectedRollSlotIndex! >= 0 &&
        selectedRollSlotIndex! < board.rollArray.length &&
        board.rollArray[selectedRollSlotIndex!] != 0) {
      return [board.rollArray[selectedRollSlotIndex!]];
    }
    return board.rollArray;
  }

  void _maybeAutoSelectSolePiece() {
    if (!isLocalHumanTurn || isRollInProgress || isMoveInProgress) return;
    if (board.rollEmpty() || tipsText == "Roll again!") return;

    final activeRolls = _activeRollsForSelection();
    final bool hasPos = activeRolls.any((r) => r > 0);
    final List<int> movable = [];

    if (players[turn].numPieces < targetScore && hasPos) {
      movable.add(-1);
    }
    for (int i = 0; i < 4; i++) {
      final loc = players[turn].pieces[i].location;
      if (loc != -1 && loc != 32) {
        final ms = players[turn].pieces[i].calculateMoveset(activeRolls);
        if (ms.any((m) => m[0] != -1)) {
          movable.add(i);
        }
      }
    }

    if (movable.length == 1) {
      selectPiece(movable.first, silent: true);
    }
  }

  void selectPiece(int pieceIndex, {bool silent = false}) {
    if (isMoveInProgress || isRollInProgress || isGameOver) return;
    if (!isLocalHumanTurn) return;

    selectedPieceIndex = pieceIndex;
    highlightedTiles.clear();
    movePreviews.clear();

    Piece piece;
    if (pieceIndex == -1) {
      int available =
          players[turn].findAvailablePiece(maxPieces: targetScore);
      if (available == -1) {
        selectedPieceIndex = null;
        return;
      }
      piece = players[turn].pieces[available];
    } else {
      piece = players[turn].pieces[pieceIndex];
      if (piece.location == -1 || piece.location == 32) {
        selectedPieceIndex = null;
        return;
      }
    }

    final rollsToUse = _activeRollsForSelection();
    currentMoveSet = piece.calculateMoveset(rollsToUse);

    // Prefer smaller positive roll when multiple rolls reach the same tile (e.g. finishing at 32)
    currentMoveSet.sort((a, b) => a[1].abs().compareTo(b[1].abs()));

    for (var move in currentMoveSet) {
      int dest = move[0];
      int rollUsed = move[1];
      if (dest == -1) continue;
      highlightedTiles.add(dest);

      if (!movePreviews.containsKey(dest)) {
        final bool willCapture = dest != 32 &&
            players[oppTurn].pieces.any((p) => p.location == dest);
        final bool willStack = dest != 32 &&
            players[turn].pieces.asMap().entries.any(
                  (e) => e.key != pieceIndex && e.value.location == dest,
                );
        final bool isShortcut = dest == 5 || dest == 10 || dest == 22;
        final bool isFinish = dest == 32;
        final pathTiles = calculateMoveWaypoints(piece.location, dest, rollUsed);

        movePreviews[dest] = MovePreviewInfo(
          dest: dest,
          rollUsed: rollUsed,
          willCapture: willCapture,
          willStack: willStack,
          isShortcut: isShortcut,
          isFinish: isFinish,
          pathTiles: pathTiles,
        );
      }
    }

    if (!silent) {
      SoundService.instance.play("tap");
    }
    tipsText = highlightedTiles.isEmpty
        ? "No moves for this roll filter — tap roll circle to clear."
        : "Tap a highlighted tile to move.";
    notifyListeners();
  }

  void cancelSelection() {
    selectedPieceIndex = null;
    highlightedTiles.clear();
    movePreviews.clear();
    currentMoveSet.clear();
    tipsText = "Select a piece to move.";
    notifyListeners();
  }

  // ============================================================================
  // EXECUTE MOVE
  // ============================================================================
  Future<void> makeMove(int dest, {int? forcedRollUsed}) async {
    if (selectedPieceIndex == null || !highlightedTiles.contains(dest)) return;

    final int token = _sessionToken;
    _pushUndoSnapshot();

    int pieceIdx = selectedPieceIndex!;
    int startPieceIndex = pieceIdx;
    if (pieceIdx == -1) {
      startPieceIndex =
          players[turn].findAvailablePiece(maxPieces: targetScore);
      if (startPieceIndex == -1) return;
      players[turn].numPieces += 1;
    }

    animatingPieceIndex = startPieceIndex;
    animatingPlayerIndex = turn;
    selectedPieceIndex = null;
    selectedRollSlotIndex = null;
    highlightedTiles.clear();
    movePreviews.clear();

    final piece = players[turn].pieces[startPieceIndex];
    int startLocation = piece.location;
    bool wasMyTurn = (turn == myPlayerIndex);

    int rollUsed = forcedRollUsed ?? 0;
    if (rollUsed == 0) {
      for (var move in currentMoveSet) {
        if (move[0] == dest) {
          rollUsed = move[1];
          break;
        }
      }
    }

    currentMoveSet.clear();
    isMoveInProgress = true;
    statusText = dest == 32 ? "Heading Home!" : "Moving...";
    tipsText = "";

    final bool willStack = dest != 32 &&
        dest != -1 &&
        players[turn].pieces.asMap().entries.any(
              (e) => e.key != startPieceIndex && e.value.location == dest,
            );
    final bool willCapture = dest != 32 &&
        dest != -1 &&
        players[oppTurn].pieces.any((p) => p.location == dest);

    final activeMoveSpec = _buildActiveMove(
      playerIndex: turn,
      pieceIndex: startPieceIndex,
      stackValue: piece.value,
      startLocation: startLocation,
      dest: dest,
      rollUsed: rollUsed,
      isCapture: willCapture,
      isStack: willStack,
    );

    await _runMoveAnimation(activeMoveSpec, token);
    if (token != _sessionToken) return;

    piece.location = dest;
    board.removeRoll(rollUsed);

    bool isCapture = false;
    bool isStack = false;

    if (dest != 32 && dest != -1) {
      for (int i = 0; i < 4; i++) {
        if (players[turn].pieces[i].location == dest && i != startPieceIndex) {
          isStack = true;
          piece.addValue(players[turn].pieces[i].value);
          players[turn].pieces[i].location = -1;
          players[turn].pieces[i].resetValue();
        }
      }

      for (int i = 0; i < 4; i++) {
        if (players[oppTurn].pieces[i].location == dest) {
          isCapture = true;
          players[oppTurn].numPieces -= players[oppTurn].pieces[i].value;
          players[oppTurn].pieces[i].location = -1;
          players[oppTurn].pieces[i].resetValue();
        }
      }
    }

    isMoveInProgress = false;
    animatingPieceIndex = null;
    animatingPlayerIndex = null;

    if (dest == 32) {
      players[turn].score += piece.value;
      piece.location = 32;
      if (!activeMoveSpec.finishSfxPlayed) {
        SoundService.instance.play("finish", haptic: true, heavyHaptic: true);
      }
    } else {
      activeLandingEffect = LandingEffect(
        id: ++_nextLandingEffectId,
        tileIndex: dest,
        isCapture: isCapture,
        isStack: isStack,
      );
      if (isCapture) {
        SoundService.instance.play("capture", haptic: true, heavyHaptic: true);
      } else if (isStack) {
        SoundService.instance.play("stack", haptic: true);
      }
    }

    if (isCapture && (!isComputerPlaying || turn == 0) && (!isMultiplayer || wasMyTurn)) {
      Shop.instance.recordQuestProgress("captures");
    }

    if (isAsyncMatch) {
      if (isCapture) {
        _asyncTurnEvents.add("captured a piece!");
      } else if (dest == 32) {
        _asyncTurnEvents.add("scored!");
      } else if (isStack) {
        _asyncTurnEvents.add("stacked pieces");
      }
    }

    recalculatePlayerStats();

    if (players[turn].hasWon(targetScore: targetScore)) {
      isGameOver = true;
      winnerIndex = turn;
      statusText = turn == 0 ? "$p1Name Wins!" : "$p2Name Wins!";
      tipsText = "Game Over.";
      _finalizeGameEnd();
      notifyListeners();

      if (isMultiplayer && onSendMultiplayerAction != null && wasMyTurn) {
        onSendMultiplayerAction!({
          "type": "MOVE",
          "pieceIdx": startPieceIndex,
          "fromLoc": startLocation,
          "toLoc": dest,
          "p1Pieces": players[0].pieces.map((p) => p.location).toList(),
          "p2Pieces": players[1].pieces.map((p) => p.location).toList(),
          "p1Values": players[0].pieces.map((p) => p.value).toList(),
          "p2Values": players[1].pieces.map((p) => p.value).toList(),
          "rollUsed": getRollName(rollUsed),
          "nextTurn": turn,
          "isCapture": isCapture,
          "isStack": isStack,
          "isGameOver": true,
        });
      } else if (isAsyncMatch && wasMyTurn) {
        await _commitAsyncTurn(winner: turn);
      }
      return;
    }

    if (dest == 32) {
      SoundService.instance.playEventVoice("finish");
    } else if (isCapture) {
      SoundService.instance.playEventVoice("capture");
    } else if (isStack) {
      SoundService.instance.playEventVoice("stack");
    }

    if (isCapture) {
      statusText = "Captured Opponent's Piece!";
      tipsText = "Roll again!";
      notifyListeners();
      if (turn == 1 && isComputerPlaying) {
        await Future.delayed(Duration(milliseconds: _scaledMs(700)));
        if (token != _sessionToken) return;
        rollSticks();
      }
    } else {
      if (board.rollEmpty() ||
          (board.hasOnlyNegativeRoll() && players[turn].hasNoPiecesOnBoard())) {
        await endTurn(suppressAsyncSubmit: false);
      } else {
        statusText = turn == 0 ? "$p1Name's Move" : "$p2Name's Move";
        tipsText = "Select next piece to move.";
        notifyListeners();

        if (turn == 1 && isComputerPlaying) {
          await Future.delayed(Duration(milliseconds: _scaledMs(650)));
          if (token != _sessionToken) return;
          executeComputerMove();
        } else {
          _maybeAutoSelectSolePiece();
        }
      }
    }

    if (isMultiplayer && onSendMultiplayerAction != null && wasMyTurn) {
      onSendMultiplayerAction!({
        "type": "MOVE",
        "pieceIdx": startPieceIndex,
        "fromLoc": startLocation,
        "toLoc": dest,
        "p1Pieces": players[0].pieces.map((p) => p.location).toList(),
        "p2Pieces": players[1].pieces.map((p) => p.location).toList(),
        "p1Values": players[0].pieces.map((p) => p.value).toList(),
        "p2Values": players[1].pieces.map((p) => p.value).toList(),
        "rollUsed": getRollName(rollUsed),
        "nextTurn": turn,
        "isCapture": isCapture,
        "isStack": isStack,
      });
    }
  }

  Future<void> endTurn({bool suppressAsyncSubmit = false}) async {
    final int token = _sessionToken;
    final bool wasMyAsyncTurn = isAsyncMatch && turn == myPlayerIndex;

    board.endTurn();
    turn = board.playerTurn;
    selectedPieceIndex = null;
    selectedRollSlotIndex = null;
    highlightedTiles.clear();
    movePreviews.clear();

    if (isAsyncMatch && wasMyAsyncTurn && !suppressAsyncSubmit) {
      await _commitAsyncTurn();
      return;
    }

    if (isMultiplayer || isAsyncMatch) {
      statusText = turn == myPlayerIndex ? "Your Turn" : "Opponent's Turn";
      tipsText = turn == myPlayerIndex
          ? "Roll the sticks!"
          : "Waiting for opponent...";
    } else {
      statusText = turn == 0 ? "$p1Name's Turn" : "$p2Name's Turn";
      tipsText = "Roll the sticks!";
    }
    notifyListeners();

    if (turn == 1 && isComputerPlaying) {
      Future.delayed(Duration(milliseconds: _scaledMs(650)), () {
        if (token != _sessionToken || isGameOver) return;
        rollSticks();
      });
    }
  }

  Future<void> _commitAsyncTurn({int? winner}) async {
    if (!isAsyncMatch || onSubmitAsyncTurn == null) return;
    asyncTurnSubmitted = true;
    statusText = winner != null ? statusText : "Sending turn...";
    tipsText = "Syncing with server...";
    notifyListeners();

    final summary = _asyncTurnEvents.isEmpty
        ? "${myPlayerIndex == 0 ? p1Name : p2Name} finished their turn"
        : "${myPlayerIndex == 0 ? p1Name : p2Name} ${_asyncTurnEvents.join(', ')}";
    _asyncTurnEvents.clear();

    final statePayload = {
      "turn": turn,
      "p1Pieces": players[0].pieces.map((p) => p.location).toList(),
      "p2Pieces": players[1].pieces.map((p) => p.location).toList(),
      "p1Values": players[0].pieces.map((p) => p.value).toList(),
      "p2Values": players[1].pieces.map((p) => p.value).toList(),
      "rollsLeft": <String>[],
      "canRoll": true,
      "isGameOver": isGameOver,
      "winnerIndex": winner ?? -1,
      "targetScore": targetScore,
    };

    try {
      await onSubmitAsyncTurn!(statePayload, summary);
      asyncLastSummary = summary;
      if (!isGameOver) {
        statusText = "Turn Sent!";
        tipsText = "Waiting for opponent to play their turn.";
      }
    } catch (e) {
      statusText = "Could not send turn";
      tipsText = e.toString().replaceAll("Exception:", "").trim();
      asyncTurnSubmitted = false;
    }
    notifyListeners();
  }

  void _finalizeGameEnd() {
    if (_hasRecordedResult) return;
    if (isAsyncMatch &&
        asyncCode != null &&
        asyncCode!.isNotEmpty &&
        Shop.instance.hasRecordedAsyncResult(asyncCode!)) {
      _hasRecordedResult = true;
      return;
    }

    if (isMultiplayer || isAsyncMatch) {
      recalculatePlayerStats();
      if (!isCompletedOnlineMatch) {
        endedWithoutCompletion = true;
        winnerIndex = null;
        lastAwardedCoins = 0;
        _hasRecordedResult = true;
        if (isAsyncMatch && asyncCode != null && asyncCode!.isNotEmpty) {
          Shop.instance.markAsyncResultRecorded(asyncCode!);
        }
        return;
      }
      winnerIndex = players[0].hasWon(targetScore: targetScore) ? 0 : 1;
    }

    _hasRecordedResult = true;
    if (isAsyncMatch && asyncCode != null && asyncCode!.isNotEmpty) {
      Shop.instance.markAsyncResultRecorded(asyncCode!);
    }

    awardCoins();

    final bool didIWin = isMultiplayer || isAsyncMatch
        ? winnerIndex == myPlayerIndex
        : (isComputerPlaying ? players[0].hasWon(targetScore: targetScore) : true);

    if (isMultiplayer || isAsyncMatch || isComputerPlaying) {
      SoundService.instance.play(
        didIWin ? "win" : "lose",
        haptic: true,
        heavyHaptic: true,
      );
      SoundService.instance.playEventVoice(didIWin ? "win" : "lose");
    } else {
      SoundService.instance.play("win", haptic: true, heavyHaptic: true);
      SoundService.instance.playEventVoice("win");
    }

    if (isMultiplayer || isAsyncMatch) {
      Shop.instance.recordMatchResult(
        won: didIWin,
        isOnline: true,
      );
    } else if (isComputerPlaying) {
      Shop.instance.recordMatchResult(
        won: didIWin,
        isOnline: false,
        aiDifficulty: aiDifficulty,
      );
    } else {
      Shop.instance.recordQuestProgress("play_matches");
    }
  }

  void awardCoins() {
    if (isComputerPlaying) {
      if (players[0].hasWon(targetScore: targetScore)) {
        lastAwardedCoins = aiDifficulty.winCoins;
        Shop.instance.addCoins(aiDifficulty.winCoins, sync: false);
      } else {
        lastAwardedCoins = 1;
        Shop.instance.addCoins(1, sync: false);
      }
    } else if (isMultiplayer || isAsyncMatch) {
      if (!isCompletedOnlineMatch) {
        lastAwardedCoins = 0;
        return;
      }
      final winIdx = players[0].hasWon(targetScore: targetScore) ? 0 : 1;
      if (winIdx == myPlayerIndex) {
        lastAwardedCoins = 5;
        Shop.instance.addCoins(5, sync: false);
      } else {
        lastAwardedCoins = 2;
        Shop.instance.addCoins(2, sync: false);
      }
    } else {
      lastAwardedCoins = 1;
      Shop.instance.addCoins(1, sync: true);
    }
  }

  void handleOpponentLeft({
    String reasonText = "Opponent Left",
    String details = "Match ended early — online wins require a finished game.",
  }) {
    if (isGameOver) return;
    isGameOver = true;
    endedWithoutCompletion = true;
    winnerIndex = null;
    opponentReconnecting = false;
    turnDeadline = null;
    lastAwardedCoins = 0;
    statusText = reasonText;
    tipsText = details;
    _hasRecordedResult = true;
    notifyListeners();
  }

  // ============================================================================
  // PATH CALCULATION
  // ============================================================================

  /// Returns the complete ordered list of board tiles for a move, including the
  /// starting tile (tile 0 when entering from off-board) and ending with [dest]
  /// (with 32 appearing at most once at the end when finishing).
  List<int> calculateMoveWaypoints(int start, int dest, int rollUsed) {
    final pathChars = board.calculatePath(start, dest, rollUsed);
    final intermediate = calculateIntermediateTiles(start, dest, pathChars);
    final int originTile = start == -1 ? 0 : start;
    final List<int> waypoints = [originTile];
    for (final tile in intermediate) {
      if (waypoints.last != tile) {
        waypoints.add(tile);
      }
    }
    return waypoints;
  }

  List<int> calculateIntermediateTiles(
    int start,
    int dest,
    List<String> pathChars,
  ) {
    final List<int> path = [];
    int current = start;

    for (final String dir in pathChars) {
      if (dir == 'F') {
        if (path.isEmpty || path.last != dest) {
          path.add(dest);
        }
        current = dest;
        break;
      } else {
        final next = getNextTileInDirection(current, dir);
        if (next != current) {
          current = next;
          path.add(current);
        }
      }
    }

    if (path.isEmpty || path.last != dest) {
      path.add(dest);
    }
    return path;
  }

  int getNextTileInDirection(int current, String dir) {
    if (current == -1) return 1;

    switch (dir) {
      case 'U':
        // Forward along right edge: 0 -> 1 -> 2 -> 3 -> 4 -> 5
        if (current >= 0 && current < 5) return current + 1;
        // Backward (Back-Do) along left edge: 15 -> 14 -> 13 -> 12 -> 11 -> 10
        if (current > 10 && current <= 15) return current - 1;
        break;
      case 'D':
        // Forward along left edge: 10 -> 11 -> 12 -> 13 -> 14 -> 15
        if (current >= 10 && current < 15) return current + 1;
        // Backward (Back-Do) along right edge: 5 -> 4 -> 3 -> 2 -> 1 -> 0
        if (current > 0 && current <= 5) return current - 1;
        break;
      case 'L':
        // Forward along top edge: 5 -> 6 -> 7 -> 8 -> 9 -> 10
        if (current >= 5 && current < 10) return current + 1;
        // Backward (Back-Do) along bottom edge: 0 -> 19 -> 18 -> 17 -> 16 -> 15
        if (current == 0) return 19;
        if (current > 15 && current <= 19) return current - 1;
        break;
      case 'R':
        // Forward along bottom edge: 15 -> 16 -> 17 -> 18 -> 19 -> 0
        if (current >= 15 && current < 20) {
          return (current + 1 == 20) ? 0 : current + 1;
        }
        // Backward (Back-Do) along top edge: 10 -> 9 -> 8 -> 7 -> 6 -> 5
        if (current > 5 && current <= 10) return current - 1;
        break;
      case 'A':
        // Backward (Back-Do) along top-right <-> bottom-left diagonal
        if (current == 15) return 24;
        if (current == 24) return 23;
        if (current == 23) return 22;
        if (current == 22) return 21;
        if (current == 21) return 20;
        if (current == 20) return 5;
        break;
      case 'B':
        // Forward along top-left <-> bottom-right diagonal
        if (current == 10) return 25;
        if (current == 25) return 26;
        if (current == 26) return 22;
        if (current == 22) return 27;
        if (current == 27) return 28;
        if (current == 28) return 0;
        break;
      case 'C':
        // Forward along top-right <-> bottom-left diagonal
        if (current == 5) return 20;
        if (current == 20) return 21;
        if (current == 21) return 22;
        if (current == 22) return 23;
        if (current == 23) return 24;
        if (current == 24) return 15;
        break;
      case 'E':
        // Backward (Back-Do) along top-left <-> bottom-right diagonal
        if (current == 0) return 28;
        if (current == 28) return 27;
        if (current == 27) return 22;
        if (current == 22) return 26;
        if (current == 26) return 25;
        if (current == 25) return 10;
        break;
    }
    return current;
  }

  // ============================================================================
  // AI MOVE EXECUTION
  // ============================================================================
  Future<void> executeComputerMove() async {
    if (isGameOver) return;
    final int token = _sessionToken;

    final decision = Computer.selectMoveDetailed(
      players,
      board.rollArray,
      difficulty: aiDifficulty,
      targetScore: targetScore,
    );

    if (decision == null) {
      await endTurn();
      return;
    }

    selectedPieceIndex = decision.pieceIndex;
    Piece piece = decision.pieceIndex == -1
        ? players[1].pieces[players[1].findAvailablePiece(maxPieces: targetScore)]
        : players[1].pieces[decision.pieceIndex];
    currentMoveSet = piece.calculateMoveset(board.rollArray);
    highlightedTiles = {decision.destination};

    statusText = "Computer is choosing...";
    tipsText = "";
    notifyListeners();

    await Future.delayed(Duration(milliseconds: _scaledMs(580)));
    if (token != _sessionToken || isGameOver) return;
    await makeMove(decision.destination, forcedRollUsed: decision.rollUsed);
  }

  String getRollName(int val) {
    switch (val) {
      case -1:
        return "Back-Do";
      case 1:
        return "Do";
      case 2:
        return "Gae";
      case 3:
        return "Geol";
      case 4:
        return "Yut";
      case 5:
        return "Mo";
      default:
        return "";
    }
  }

  int getRollValue(String name) {
    switch (name) {
      case "Back-Do":
        return -1;
      case "Do":
        return 1;
      case "Gae":
        return 2;
      case "Geol":
        return 3;
      case "Yut":
        return 4;
      case "Mo":
        return 5;
      default:
        return 0;
    }
  }

  // ============================================================================
  // ACCURATE OPPONENT MOVE ANIMATION (Multiplayer)
  // ============================================================================
  Future<void> animateOpponentMoveFromState(Map<String, dynamic> state) async {
    final lastMove = state["lastMove"] as Map<String, dynamic>?;
    if (lastMove == null) return;

    final int seq = (lastMove["seq"] as num?)?.toInt() ?? 0;
    final int movePlayer = (lastMove["playerIndex"] as num?)?.toInt() ?? -1;
    if (seq <= _lastAnimatedMoveSeq || movePlayer == myPlayerIndex || movePlayer < 0) {
      return;
    }
    _lastAnimatedMoveSeq = seq;

    final int pieceIdx = (lastMove["pieceIdx"] as num?)?.toInt() ?? -1;
    final int fromLoc = (lastMove["fromLoc"] as num?)?.toInt() ?? -1;
    final int toLoc = (lastMove["toLoc"] as num?)?.toInt() ?? -1;
    final String rollUsedName = (lastMove["rollUsed"] ?? "Do").toString();
    final int rollUsedVal = getRollValue(rollUsedName);

    if (pieceIdx < 0 || pieceIdx >= 4 || toLoc == -1) return;

    final int token = _sessionToken;
    final bool isCapture = lastMove["isCapture"] == true;
    final bool isStack = lastMove["isStack"] == true;
    final int stackVal = players[movePlayer].pieces[pieceIdx].value;

    isMoveInProgress = true;
    animatingPlayerIndex = movePlayer;
    animatingPieceIndex = pieceIdx;
    statusText = toLoc == 32
        ? "${movePlayer == 0 ? p1Name : p2Name} scored!"
        : "${movePlayer == 0 ? p1Name : p2Name} is moving...";
    tipsText = "";

    final activeMoveSpec = _buildActiveMove(
      playerIndex: movePlayer,
      pieceIndex: pieceIdx,
      stackValue: stackVal,
      startLocation: fromLoc,
      dest: toLoc,
      rollUsed: rollUsedVal,
      isCapture: isCapture,
      isStack: isStack,
    );

    await _runMoveAnimation(activeMoveSpec, token);
    if (token != _sessionToken) return;

    players[movePlayer].pieces[pieceIdx].location = toLoc;

    bool opponentMoveWins =
        state["isGameOver"] == true || lastMove["isGameOver"] == true;
    if (!opponentMoveWins && toLoc == 32) {
      final int stateTarget =
          (state["targetScore"] as num?)?.toInt() == 3 ? 3 : targetScore;
      final List<dynamic> posList =
          (movePlayer == 0 ? state["p1Pieces"] : state["p2Pieces"]) as List? ??
              const [];
      final List<dynamic> valList =
          (movePlayer == 0 ? state["p1Values"] : state["p2Values"]) as List? ??
              const [];
      int projectedScore = 0;
      for (int i = 0; i < posList.length; i++) {
        if ((posList[i] as num).toInt() == 32) {
          projectedScore += i < valList.length ? (valList[i] as num).toInt() : 1;
        }
      }
      if (projectedScore >= stateTarget) {
        opponentMoveWins = true;
      }
    }

    if (toLoc == 32) {
      if (!activeMoveSpec.finishSfxPlayed) {
        SoundService.instance.play("finish", haptic: true);
      }
      if (!opponentMoveWins) {
        SoundService.instance.playEventVoice("finish");
      }
    } else {
      activeLandingEffect = LandingEffect(
        id: ++_nextLandingEffectId,
        tileIndex: toLoc,
        isCapture: isCapture,
        isStack: isStack,
      );
      if (isCapture) {
        SoundService.instance.play("capture", haptic: true);
        SoundService.instance.playEventVoice("capture");
      } else if (isStack) {
        SoundService.instance.play("stack");
        SoundService.instance.playEventVoice("stack");
      }
    }

    isMoveInProgress = false;
    animatingPlayerIndex = null;
    animatingPieceIndex = null;
  }

  void syncMultiplayerState(Map<String, dynamic> state, {bool isAsync = false}) {
    int newTurn = (state["turn"] as num?)?.toInt() ?? 0;
    List<dynamic> p1Pos = state["p1Pieces"] ?? [-1, -1, -1, -1];
    List<dynamic> p2Pos = state["p2Pieces"] ?? [-1, -1, -1, -1];
    List<dynamic> p1Val = state["p1Values"] ?? [1, 1, 1, 1];
    List<dynamic> p2Val = state["p2Values"] ?? [1, 1, 1, 1];
    List<dynamic> rolls = state["rollsLeft"] ?? [];
    bool newIsGameOver = state["isGameOver"] == true;

    if (state["targetScore"] != null) {
      targetScore = (state["targetScore"] as num).toInt() == 3 ? 3 : 4;
    }
    if (state["turnDurationSec"] != null) {
      turnDurationSec = (state["turnDurationSec"] as num).toInt();
    }
    if (state["turnDeadline"] != null) {
      turnDeadline = DateTime.fromMillisecondsSinceEpoch(
        (state["turnDeadline"] as num).toInt(),
      );
    } else {
      turnDeadline = null;
    }

    for (int i = 0; i < 4; i++) {
      players[0].pieces[i].location = (p1Pos[i] as num).toInt();
      players[0].pieces[i].resetValue();
      players[0].pieces[i].addValue((p1Val[i] as num).toInt() - 1);

      players[1].pieces[i].location = (p2Pos[i] as num).toInt();
      players[1].pieces[i].resetValue();
      players[1].pieces[i].addValue((p2Val[i] as num).toInt() - 1);
    }

    recalculatePlayerStats();

    if (players[0].hasWon(targetScore: targetScore) ||
        players[1].hasWon(targetScore: targetScore)) {
      newIsGameOver = true;
    }

    board.rollArray = List<int>.filled(5, 0);
    for (int i = 0; i < rolls.length; i++) {
      if (i < 5) {
        board.rollArray[i] = getRollValue(rolls[i] as String);
      }
    }
    board.rollIndex = rolls.length;

    turn = newTurn;
    board.playerTurn = newTurn;
    isGameOver = newIsGameOver;
    waitingForOpponent = false;
    if (isAsync) {
      asyncTurnSubmitted = (turn != myPlayerIndex);
    }

    bool canRoll = state["canRoll"] ?? true;
    bool lastActionWasCapture = state["lastActionWasCapture"] ?? false;

    if (isGameOver) {
      final bool p1Won = players[0].hasWon(targetScore: targetScore);
      final bool p2Won = players[1].hasWon(targetScore: targetScore);
      final bool hasCompletedWinner =
          (p1Won || p2Won) && (!isAsync || asyncHasOpponent);

      if (hasCompletedWinner) {
        endedWithoutCompletion = false;
        winnerIndex = p1Won ? 0 : 1;
        statusText = winnerIndex == 0 ? "$p1Name Wins!" : "$p2Name Wins!";
        tipsText = "Game Over.";
      } else {
        endedWithoutCompletion = true;
        winnerIndex = null;
        lastAwardedCoins = 0;
        final endReason = (state["endReason"] ?? "").toString();
        if (endReason == "timeout") {
          statusText = "Match Ended (Timeout)";
          tipsText = "Match ended early — online wins require a finished game.";
        } else if (endReason == "forfeit" ||
            endReason == "disconnect_timeout" ||
            endReason == "resigned") {
          statusText = "Opponent Left";
          tipsText = "Match ended early — online wins require a finished game.";
        } else {
          statusText = "Match Ended Early";
          tipsText = "Match did not finish — no online win counted.";
        }
      }
      _finalizeGameEnd();
    } else {
      if (board.rollEmpty()) {
        if (lastActionWasCapture) {
          statusText = turn == myPlayerIndex
              ? "Captured Opponent's Piece!"
              : "Opponent Captured Your Piece!";
          tipsText = turn == myPlayerIndex
              ? "Roll again!"
              : "Opponent is rolling again...";
        } else {
          statusText =
              turn == myPlayerIndex ? "Your Turn" : "Opponent's Turn";
          tipsText = turn == myPlayerIndex
              ? "Roll the sticks!"
              : (isAsync
                  ? (asyncLastSummary.isNotEmpty
                      ? asyncLastSummary
                      : "Waiting for opponent's move...")
                  : "Waiting for opponent...");
        }
      } else {
        if (canRoll && turn == myPlayerIndex) {
          statusText = "Rolled ${rolls.isNotEmpty ? rolls.last : ''}!";
          tipsText = "Roll again!";
        } else {
          statusText =
              turn == myPlayerIndex ? "Your Move" : "Opponent's Move";
          tipsText = turn == myPlayerIndex
              ? "Select a piece to move."
              : "Opponent is choosing...";
        }
      }
    }

    notifyListeners();
  }

  void recalculatePlayerStats() {
    for (int p = 0; p < 2; p++) {
      int totalEntered = 0;
      int scoreVal = 0;

      for (int i = 0; i < 4; i++) {
        if (players[p].pieces[i].location != -1) {
          totalEntered += players[p].pieces[i].value;
          if (players[p].pieces[i].location == 32) {
            scoreVal += players[p].pieces[i].value;
          }
        }
      }

      players[p].numPieces = totalEntered;
      players[p].score = scoreVal;
    }
  }

  @override
  void dispose() {
    _cancelActiveMoveAnimation();
    _p1EmoteTimer?.cancel();
    _p2EmoteTimer?.cancel();
    super.dispose();
  }
}
