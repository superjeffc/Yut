import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../domain/matchmaking_service.dart';
import '../domain/shop.dart';

class GlobalMatchmakingOverlay extends StatelessWidget {
  final Widget child;
  final void Function(PendingMatch match) onAcceptMatch;

  const GlobalMatchmakingOverlay({
    super.key,
    required this.child,
    required this.onAcceptMatch,
  });

  String _formatElapsed(int seconds) {
    final m = seconds ~/ 60;
    final s = seconds % 60;
    return "$m:${s.toString().padLeft(2, '0')}";
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<MatchmakingService>(
      builder: (context, mm, _) {
        return Stack(
          children: [
            child,

            // Slim floating pill when searching in the background (e.g. while playing AI!)
            if (mm.isSearching && mm.isBackgroundMode && mm.pendingMatch == null)
              Positioned(
                top: MediaQuery.of(context).padding.top + 8,
                left: 0,
                right: 0,
                child: Center(
                  child: Material(
                    color: Colors.transparent,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF1A252F).withValues(alpha: 0.94),
                        borderRadius: BorderRadius.circular(22),
                        border: Border.all(
                          color: Colors.cyanAccent.withValues(alpha: 0.75),
                          width: 1.5,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.4),
                            blurRadius: 10,
                          ),
                        ],
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.cyanAccent,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            "Online queue • ${_formatElapsed(mm.waitSeconds)}",
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(width: 8),
                          GestureDetector(
                            onTap: () => mm.cancelSearch(),
                            child: const Icon(
                              Icons.close,
                              color: Colors.white70,
                              size: 16,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),

            // Match Found Accept/Decline Banner!
            if (mm.pendingMatch != null)
              Positioned(
                top: MediaQuery.of(context).padding.top + 10,
                left: 14,
                right: 14,
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 460),
                    child: Material(
                      color: Colors.transparent,
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: const Color(0xFF1D2D3A),
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(
                            color: Colors.amberAccent,
                            width: 2,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.55),
                              blurRadius: 18,
                              offset: const Offset(0, 6),
                            ),
                          ],
                        ),
                        child: Row(
                          children: [
                            Image.asset(
                              Shop.instance.getIconImagePath(
                                mm.pendingMatch!.opponentAvatar,
                              ),
                              width: 40,
                              height: 40,
                              errorBuilder: (_, __, ___) => const Icon(
                                Icons.sports_esports,
                                color: Colors.amberAccent,
                                size: 32,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    "Match Found! (${mm.pendingSecondsLeft}s)",
                                    style: const TextStyle(
                                      color: Colors.amberAccent,
                                      fontWeight: FontWeight.w900,
                                      fontSize: 14,
                                    ),
                                  ),
                                  Text(
                                    "vs. ${mm.pendingMatch!.opponentName}",
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 13,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            TextButton(
                              onPressed: () => mm.declinePendingMatch(),
                              child: const Text(
                                "Later",
                                style: TextStyle(color: Colors.white60),
                              ),
                            ),
                            ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF27AE60),
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 8,
                                ),
                              ),
                              onPressed: () {
                                final m = mm.consumePendingMatch();
                                if (m != null) {
                                  onAcceptMatch(m);
                                }
                              },
                              child: const Text(
                                "JOIN",
                                style: TextStyle(fontWeight: FontWeight.bold),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}
