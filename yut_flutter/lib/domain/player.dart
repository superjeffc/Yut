import 'piece.dart';

class Player {
  int score = 0; // First to targetScore (default 4, or 3 in Blitz) wins
  int numPieces = 0; // Number of active + finished pieces entered

  late List<Piece> pieces;

  Player() {
    pieces = List.generate(4, (_) => Piece());
  }

  // Finds the next available piece off the board
  int findAvailablePiece({int maxPieces = 4}) {
    if (numPieces >= maxPieces) return -1;
    for (int i = 0; i < 4; i++) {
      if (pieces[i].location == -1) {
        return i;
      }
    }
    return -1; // No pieces off-board
  }

  bool hasNoPiecesOnBoard() {
    return numPieces == score;
  }

  bool hasAllPiecesOnBoard({int maxPieces = 4}) {
    return numPieces >= maxPieces;
  }

  bool hasWon({int targetScore = 4}) {
    return score >= targetScore;
  }

  void reset() {
    score = 0;
    numPieces = 0;
    for (var piece in pieces) {
      piece.reset();
    }
  }
}
