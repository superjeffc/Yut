import 'dart:math';
import 'board.dart';
import 'player.dart';

enum AiDifficulty {
  easy,
  normal,
  hard;

  String get label {
    switch (this) {
      case AiDifficulty.easy:
        return "Easy";
      case AiDifficulty.normal:
        return "Normal";
      case AiDifficulty.hard:
        return "Hard";
    }
  }

  String get subtitle {
    switch (this) {
      case AiDifficulty.easy:
        return "Relaxed & casual • +2 coins";
      case AiDifficulty.normal:
        return "Balanced strategy • +3 coins";
      case AiDifficulty.hard:
        return "Danger-aware master • +5 coins";
    }
  }

  int get winCoins {
    switch (this) {
      case AiDifficulty.easy:
        return 2;
      case AiDifficulty.normal:
        return 3;
      case AiDifficulty.hard:
        return 5;
    }
  }

  static AiDifficulty fromName(String? raw) {
    switch (raw) {
      case "easy":
        return AiDifficulty.easy;
      case "hard":
        return AiDifficulty.hard;
      default:
        return AiDifficulty.normal;
    }
  }
}

class ComputerMove {
  final int pieceIndex; // -1 for off-board piece, 0..3 for on-board piece
  final int destination;
  final int rollUsed;

  const ComputerMove({
    required this.pieceIndex,
    required this.destination,
    required this.rollUsed,
  });
}

class Computer {
  static final Set<int> shortcuts = {5, 10, 22};
  static final Random _rand = Random();

  static const Map<int, double> _rollProbabilities = {
    -1: 1 / 16,
    1: 3 / 16,
    2: 6 / 16,
    3: 4 / 16,
    4: 1 / 16,
    5: 1 / 16,
  };

  // Backward-compatible signature returning [pieceIndex, destinationTile]
  static List<int> selectMove(
    List<Player> players,
    List<int> rollArray, {
    AiDifficulty difficulty = AiDifficulty.normal,
    int targetScore = 4,
    int aiPlayerIndex = 1,
    List<bool>? eliminatedPlayers,
  }) {
    final move = selectMoveDetailed(
      players,
      rollArray,
      difficulty: difficulty,
      targetScore: targetScore,
      aiPlayerIndex: aiPlayerIndex,
      eliminatedPlayers: eliminatedPlayers,
    );
    if (move == null) return [-2, -2];
    return [move.pieceIndex, move.destination];
  }

  static ComputerMove? selectMoveDetailed(
    List<Player> players,
    List<int> rollArray, {
    AiDifficulty difficulty = AiDifficulty.normal,
    int targetScore = 4,
    int aiPlayerIndex = 1,
    List<bool>? eliminatedPlayers,
  }) {
    if (players.isEmpty ||
        aiPlayerIndex < 0 ||
        aiPlayerIndex >= players.length) {
      return null;
    }
    final Player ai = players[aiPlayerIndex];
    final List<Player> opponents = [];
    for (int p = 0; p < players.length; p++) {
      if (p == aiPlayerIndex) continue;
      if (eliminatedPlayers != null &&
          p < eliminatedPlayers.length &&
          eliminatedPlayers[p]) {
        continue;
      }
      opponents.add(players[p]);
    }

    final List<ComputerMove> candidates = [];
    bool addedOffBoard = false;

    for (int i = 0; i < 4; i++) {
      final piece = ai.pieces[i];
      if (piece.location == 32) continue;

      if (piece.location == -1) {
        if (addedOffBoard || ai.numPieces >= targetScore) continue;
        addedOffBoard = true;
        final moveSet = piece.calculateMoveset(rollArray);
        for (final m in moveSet) {
          final dest = m[0];
          final roll = m[1];
          if (dest != -1 && roll > 0) {
            candidates.add(ComputerMove(
              pieceIndex: -1,
              destination: dest,
              rollUsed: roll,
            ));
          }
        }
      } else {
        final moveSet = piece.calculateMoveset(rollArray);
        for (final m in moveSet) {
          final dest = m[0];
          final roll = m[1];
          if (dest != -1) {
            candidates.add(ComputerMove(
              pieceIndex: i,
              destination: dest,
              rollUsed: roll,
            ));
          }
        }
      }
    }

    if (candidates.isEmpty) return null;

    // Deduplicate identical (pieceIndex, dest, rollUsed)
    final unique = <String, ComputerMove>{};
    for (final c in candidates) {
      unique["${c.pieceIndex}:${c.destination}:${c.rollUsed}"] = c;
    }
    final list = unique.values.toList();

    // Easy AI: plays casually with frequent random legal picks
    if (difficulty == AiDifficulty.easy) {
      if (_rand.nextDouble() < 0.45) {
        return list[_rand.nextInt(list.length)];
      }
    }

    double bestScore = -1e9;
    List<ComputerMove> bestMoves = [];

    for (final candidate in list) {
      final score = _evaluateMove(
        candidate,
        ai: ai,
        opponents: opponents,
        difficulty: difficulty,
        targetScore: targetScore,
      );
      if (score > bestScore + 0.01) {
        bestScore = score;
        bestMoves = [candidate];
      } else if ((score - bestScore).abs() <= 0.01) {
        bestMoves.add(candidate);
      }
    }

    return bestMoves[_rand.nextInt(bestMoves.length)];
  }

  static double _evaluateMove(
    ComputerMove move, {
    required Player ai,
    required List<Player> opponents,
    required AiDifficulty difficulty,
    required int targetScore,
  }) {
    final bool isOffBoard = move.pieceIndex == -1;
    final int startLoc = isOffBoard ? -1 : ai.pieces[move.pieceIndex].location;
    final int movingValue = isOffBoard ? 1 : ai.pieces[move.pieceIndex].value;
    final int dest = move.destination;

    double score = 0;

    // 1. Finishing a piece (and winning immediately!)
    if (dest == 32) {
      if (ai.score + movingValue >= targetScore) {
        return 10000.0 - move.rollUsed; // Instant win!
      }
      score += 240.0 * movingValue;
      // Hard AI prefers spending the smallest roll needed to finish rather than wasting a 4/5
      if (difficulty == AiDifficulty.hard) {
        score += (6 - move.rollUsed) * 14.0;
      }
      return score;
    }

    // 2. Capture any opponent piece (grants bonus roll + resets enemy progress)
    int capturedValue = 0;
    int capturedOpponentScore = 0;
    for (final opp in opponents) {
      for (int k = 0; k < 4; k++) {
        if (opp.pieces[k].location == dest) {
          capturedValue += opp.pieces[k].value;
          if (opp.score > capturedOpponentScore) {
            capturedOpponentScore = opp.score;
          }
        }
      }
    }
    if (capturedValue > 0) {
      final enemyProgress = _tileProgress(dest);
      final leaderBonus = opponents.length > 1 ? capturedOpponentScore * 18.0 : 0.0;
      score += 185.0 + capturedValue * 80.0 + enemyProgress * 3.5 + leaderBonus;
    }

    // 3. Stacking with own piece
    int stackAllyValue = 0;
    for (int k = 0; k < 4; k++) {
      if (k != move.pieceIndex && ai.pieces[k].location == dest) {
        stackAllyValue += ai.pieces[k].value;
      }
    }
    final int newStackValue = movingValue + stackAllyValue;
    if (stackAllyValue > 0) {
      score += 75.0 + stackAllyValue * 25.0;
      // Avoid over-stacking all remaining pieces into one risky egg in Hard mode unless near home
      if (difficulty == AiDifficulty.hard &&
          newStackValue >= 3 &&
          _tileProgress(dest) < 14) {
        score -= 35.0;
      }
    }

    // 4. Shortcuts (corners 5, 10 and center 22)
    if (dest == 22) {
      score += 110.0;
    } else if (dest == 5) {
      score += 75.0;
    } else if (dest == 10) {
      score += 68.0;
    } else if (dest == 0) {
      // One step from finishing!
      score += 95.0 * movingValue;
    }

    // 5. Board progress delta
    final int progressBefore = _tileProgress(startLoc);
    final int progressAfter = _tileProgress(dest);
    score += (progressAfter - progressBefore) * 9.0;

    // Slight bonus for getting a second piece onto the board for flexibility
    int onBoardGroups = 0;
    for (int i = 0; i < 4; i++) {
      if (ai.pieces[i].location != -1 && ai.pieces[i].location != 32) {
        onBoardGroups++;
      }
    }
    if (isOffBoard && onBoardGroups < 2) {
      score += 22.0;
    } else if (!isOffBoard && progressBefore > 12) {
      score += 12.0 * movingValue; // Push pieces close to home
    }

    // 6. Hard AI: exact probability-weighted danger awareness across all opponents!
    final double multiOppDangerScale = opponents.length > 1 ? 0.78 : 1.0;
    if (difficulty == AiDifficulty.hard) {
      final double currentDanger = startLoc == -1
          ? 0.0
          : _captureProbabilityAgainstAll(startLoc, opponents, targetScore);
      final double destDanger =
          _captureProbabilityAgainstAll(dest, opponents, targetScore);

      // Escaping high danger is valuable, especially for big stacks or far-along pieces
      final double pieceWorth =
          movingValue * (1.0 + progressBefore / 18.0);
      score += currentDanger * 140.0 * pieceWorth * multiOppDangerScale;

      // Walking into danger is penalized (less if we just captured the threat at dest)
      final double destWorth =
          newStackValue * (1.0 + progressAfter / 18.0);
      final double adjustedDestDanger =
          capturedValue > 0 ? destDanger * 0.55 : destDanger;
      score -= adjustedDestDanger * 165.0 * destWorth * multiOppDangerScale;

      // Bonus for sitting right behind enemy pieces (2-3 tiles back = high future capture odds)
      double threaten = 0.0;
      for (final opp in opponents) {
        threaten += _threatenBonus(dest, opp);
      }
      final double threatenScale =
          opponents.length > 1 ? 1.0 / (opponents.length * 0.65) : 1.0;
      score += threaten * 28.0 * threatenScale;
    } else if (difficulty == AiDifficulty.normal) {
      // Mild danger avoidance in Normal
      final double destDanger =
          _captureProbabilityAgainstAll(dest, opponents, targetScore);
      score -= destDanger * 45.0 * newStackValue * multiOppDangerScale;
    } else {
      // Easy adds gentle noise
      score += (_rand.nextDouble() - 0.5) * 40.0;
    }

    return score;
  }

  static double _captureProbabilityAgainstAll(
    int tile,
    List<Player> opponents,
    int targetScore,
  ) {
    if (tile == -1 || tile == 32 || opponents.isEmpty) return 0.0;
    double safeProb = 1.0;
    for (final opp in opponents) {
      final p = _captureProbabilityAt(tile, opp, targetScore);
      safeProb *= (1.0 - p.clamp(0.0, 1.0));
    }
    return 1.0 - safeProb;
  }

  static double _captureProbabilityAt(
    int tile,
    Player opponent,
    int targetScore,
  ) {
    if (tile == -1 || tile == 32) return 0.0;
    double safeProb = 1.0;

    // Threat from opponent pieces already on board
    for (int k = 0; k < 4; k++) {
      final oppLoc = opponent.pieces[k].location;
      if (oppLoc == -1 || oppLoc == 32) continue;
      double pieceHitProb = 0.0;
      for (final entry in _rollProbabilities.entries) {
        final dests = Board.calculateLocation(entry.key, oppLoc);
        if (dests.any((d) => d[0] == tile)) {
          pieceHitProb += entry.value;
        }
      }
      safeProb *= (1.0 - pieceHitProb.clamp(0.0, 1.0));
    }

    // Threat from opponent spawning a new piece off-board onto tiles 1..5
    if (opponent.numPieces < targetScore && tile >= 1 && tile <= 5) {
      final spawnProb = _rollProbabilities[tile] ?? 0.0;
      safeProb *= (1.0 - spawnProb);
    }

    return 1.0 - safeProb;
  }

  static double _threatenBonus(int myTile, Player opponent) {
    double hitProb = 0.0;
    for (final entry in _rollProbabilities.entries) {
      final dests = Board.calculateLocation(entry.key, myTile);
      for (int k = 0; k < 4; k++) {
        final oppLoc = opponent.pieces[k].location;
        if (oppLoc == -1 || oppLoc == 32) continue;
        if (dests.any((d) => d[0] == oppLoc)) {
          hitProb += entry.value * opponent.pieces[k].value;
        }
      }
    }
    return hitProb;
  }

  static int _tileProgress(int loc) {
    if (loc == -1) return 0;
    if (loc == 32) return 24;
    if (loc == 0) return 20;
    if (loc >= 1 && loc <= 19) return loc;
    switch (loc) {
      case 20:
        return 9;
      case 21:
        return 11;
      case 22:
        return 16; // Center shortcut: only 4 steps from home
      case 23:
        return 13;
      case 24:
        return 14;
      case 25:
        return 14;
      case 26:
        return 15;
      case 27:
        return 18;
      case 28:
        return 19;
      default:
        return 0;
    }
  }
}
