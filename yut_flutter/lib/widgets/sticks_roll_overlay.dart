import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';

class SticksRollOverlay extends StatefulWidget {
  final int rollValue;
  final bool showResult;
  final VoidCallback? onTapSkip;

  const SticksRollOverlay({
    super.key,
    required this.rollValue,
    required this.showResult,
    this.onTapSkip,
  });

  @override
  State<SticksRollOverlay> createState() => _SticksRollOverlayState();
}

class _SticksRollOverlayState extends State<SticksRollOverlay> {
  late Timer _animationTimer;
  int _currentFrame = 1;
  final Random _rand = Random();

  @override
  void initState() {
    super.initState();
    _animationTimer = Timer.periodic(const Duration(milliseconds: 90), (_) {
      if (!widget.showResult && mounted) {
        setState(() {
          _currentFrame = _rand.nextInt(10) + 1;
        });
      }
    });
  }

  @override
  void dispose() {
    _animationTimer.cancel();
    super.dispose();
  }

  _RollDisplayMeta _metaFor(int val) {
    switch (val) {
      case -1:
        return const _RollDisplayMeta(
          korean: "뒷도",
          english: "BACK-DO",
          steps: "-1",
          subtitle: "Move 1 tile backward",
          accent: Color(0xFFE67E22),
          flatCount: 1,
          isBackDo: true,
        );
      case 1:
        return const _RollDisplayMeta(
          korean: "도",
          english: "DO",
          steps: "+1",
          subtitle: "1 flat side up",
          accent: Color(0xFF56AFC1),
          flatCount: 1,
        );
      case 2:
        return const _RollDisplayMeta(
          korean: "개",
          english: "GAE",
          steps: "+2",
          subtitle: "2 flat sides up",
          accent: Color(0xFF3498DB),
          flatCount: 2,
        );
      case 3:
        return const _RollDisplayMeta(
          korean: "걸",
          english: "GEOL",
          steps: "+3",
          subtitle: "3 flat sides up",
          accent: Color(0xFF2ECC71),
          flatCount: 3,
        );
      case 4:
        return const _RollDisplayMeta(
          korean: "윷",
          english: "YUT",
          steps: "+4",
          subtitle: "4 flat sides • BONUS ROLL!",
          accent: Color(0xFFF1C40F),
          flatCount: 4,
          isBonus: true,
        );
      case 5:
        return const _RollDisplayMeta(
          korean: "모",
          english: "MO",
          steps: "+5",
          subtitle: "All round sides • BONUS ROLL!",
          accent: Color(0xFFAB47BC),
          flatCount: 0,
          isBonus: true,
        );
      default:
        return const _RollDisplayMeta(
          korean: "",
          english: "ROLL",
          steps: "",
          subtitle: "",
          accent: Colors.cyan,
          flatCount: 2,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final meta = _metaFor(widget.rollValue);
    final screenWidth = MediaQuery.of(context).size.width;

    return GestureDetector(
      onTap: widget.onTapSkip,
      behavior: HitTestBehavior.opaque,
      child: Container(
        color: Colors.black.withValues(alpha: 0.62),
        child: Center(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 180),
            child: widget.showResult
                ? _buildLandedView(meta, screenWidth)
                : _buildTumblingView(screenWidth),
          ),
        ),
      ),
    );
  }

  Widget _buildTumblingView(double screenWidth) {
    final spriteSize = screenWidth < 360 ? 150.0 : 180.0;
    return Padding(
      key: const ValueKey("tumbling"),
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            height: spriteSize,
            width: spriteSize,
            child: Image.asset(
              _currentFrame == 1
                  ? "assets/images/stick.png"
                  : "assets/images/stick$_currentFrame.png",
              fit: BoxFit.contain,
              errorBuilder: (_, _, _) =>
                  const Icon(Icons.casino, color: Colors.amber, size: 72),
            ),
          ),
          const SizedBox(height: 14),
          const FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              "THROWING STICKS...",
              style: TextStyle(
                color: Colors.white,
                fontSize: 19,
                fontWeight: FontWeight.bold,
                letterSpacing: 1.8,
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            "Tap to skip",
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.65),
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLandedView(_RollDisplayMeta meta, double screenWidth) {
    final List<bool> isFlat = List.generate(4, (i) => i < meta.flatCount);
    final bool compact = screenWidth < 370;

    return ConstrainedBox(
      key: const ValueKey("landed"),
      constraints: BoxConstraints(
        maxWidth: min(screenWidth - 28, 350),
      ),
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 18 : 24,
          vertical: compact ? 16 : 20,
        ),
        decoration: BoxDecoration(
          color: const Color(0xFF1F2B34).withValues(alpha: 0.96),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(
            color: meta.accent.withValues(alpha: 0.85),
            width: meta.isBonus ? 3.0 : 2.0,
          ),
          boxShadow: [
            BoxShadow(
              color: meta.accent.withValues(alpha: 0.35),
              blurRadius: 24,
              spreadRadius: 2,
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Visual 4 wooden Yut sticks (scales cleanly on narrow phones)
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: List.generate(4, (index) {
                  final flat = isFlat[index];
                  final isBackDoStick = meta.isBackDo && index == 0;
                  final tilt = (index - 1.5) * 0.045;
                  return Padding(
                    padding: EdgeInsets.symmetric(horizontal: compact ? 5 : 7),
                    child: Transform.rotate(
                      angle: tilt,
                      child: _YutStickVisual(
                        isFlatSideUp: flat,
                        isBackDoMarked: isBackDoStick,
                        compact: compact,
                      ),
                    ),
                  );
                }),
              ),
            ),
            const SizedBox(height: 16),
            // Korean + English + Step badge (never overflows on 320px!)
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Text(
                    meta.korean,
                    style: TextStyle(
                      color: meta.accent,
                      fontSize: compact ? 24 : 28,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    meta.english,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: compact ? 20 : 24,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 1.2,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: meta.accent,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Text(
                      meta.steps,
                      style: const TextStyle(
                        color: Colors.black,
                        fontSize: 15,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            Text(
              meta.subtitle,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: meta.isBonus ? Colors.amberAccent : Colors.white70,
                fontSize: 12.5,
                fontWeight: meta.isBonus ? FontWeight.bold : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _YutStickVisual extends StatelessWidget {
  final bool isFlatSideUp;
  final bool isBackDoMarked;
  final bool compact;

  const _YutStickVisual({
    required this.isFlatSideUp,
    required this.isBackDoMarked,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: compact ? 26 : 30,
      height: compact ? 96 : 112,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(isFlatSideUp ? 7 : 15),
        gradient: isFlatSideUp
            ? const LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                colors: [
                  Color(0xFFF3DDB3),
                  Color(0xFFE7C48B),
                  Color(0xFFD5A96A),
                ],
              )
            : const LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                colors: [
                  Color(0xFF4E342E),
                  Color(0xFF8D5524),
                  Color(0xFF3E2723),
                ],
              ),
        border: Border.all(
          color: isBackDoMarked
              ? const Color(0xFFE74C3C)
              : (isFlatSideUp
                  ? const Color(0xFFB58342)
                  : const Color(0xFF2D1912)),
          width: isBackDoMarked ? 2.2 : 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.45),
            blurRadius: 6,
            offset: const Offset(2, 4),
          ),
        ],
      ),
      child: isFlatSideUp
          ? Column(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: isBackDoMarked
                  ? [
                      const Text(
                        "X",
                        style: TextStyle(
                          color: Color(0xFFC0392B),
                          fontSize: 12,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      Container(
                        width: 11,
                        height: 11,
                        decoration: const BoxDecoration(
                          color: Color(0xFFE74C3C),
                          shape: BoxShape.circle,
                        ),
                      ),
                      const Text(
                        "X",
                        style: TextStyle(
                          color: Color(0xFFC0392B),
                          fontSize: 12,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ]
                  : const [
                      Text(
                        "X",
                        style: TextStyle(
                          color: Color(0xFF7B4F24),
                          fontSize: 11,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      Text(
                        "X",
                        style: TextStyle(
                          color: Color(0xFF7B4F24),
                          fontSize: 11,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      Text(
                        "X",
                        style: TextStyle(
                          color: Color(0xFF7B4F24),
                          fontSize: 11,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ],
            )
          : Center(
              child: Container(
                width: 4,
                height: compact ? 64 : 76,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
    );
  }
}

class _RollDisplayMeta {
  final String korean;
  final String english;
  final String steps;
  final String subtitle;
  final Color accent;
  final int flatCount;
  final bool isBackDo;
  final bool isBonus;

  const _RollDisplayMeta({
    required this.korean,
    required this.english,
    required this.steps,
    required this.subtitle,
    required this.accent,
    required this.flatCount,
    this.isBackDo = false,
    this.isBonus = false,
  });
}
