import 'dart:math';
import 'package:flutter/material.dart';
import '../domain/game_controller.dart';
import '../domain/shop.dart';
import '../domain/sound_service.dart';

/// Shared geometry helper so the interactive FINISH button, dashed path preview,
/// and celebratory finish animation all align cleanly with Start tile (0)
/// while avoiding overlap with tile (0) and the bottom HUD on every viewport:
/// - Tall portrait viewports: directly below tile (0).
/// - Wide desktop / landscape viewports where bottom space is tight: directly
///   to the right of tile (0), vertically centered on it.
/// - Ultra-compact narrow viewports: below tile (0), clamped above bottom HUD.
Rect? calculateFinishGateRect({
  required Map<int, Offset> tileOffsets,
  required double tileSize,
  required double width,
  required double height,
  required double bottomReserve,
}) {
  final startOff = tileOffsets[0];
  if (startOff == null) return null;

  final double finishW = min(tileSize * 2.0, 108.0);
  final double finishH = min(tileSize * 0.85, 42.0);
  final double idealTop = startOff.dy + tileSize + 4.0;
  final double maxTop = height - bottomReserve - finishH - 2.0;

  // On desktop / landscape where vertical margin below tile 0 is tight,
  // place the Finish Gate cleanly directly to the right of tile 0 if it fits.
  if (idealTop > maxTop) {
    final double rightLeft = startOff.dx + tileSize + 10.0;
    if (rightLeft + finishW <= width - 8.0) {
      final double alignedTop = (startOff.dy + (tileSize - finishH) / 2.0)
          .clamp(8.0, max(8.0, height - bottomReserve - finishH - 2.0));
      return Rect.fromLTWH(rightLeft, alignedTop, finishW, finishH);
    }
  }

  final double clampedTop = min(idealTop, maxTop);
  final double idealLeft = startOff.dx + (tileSize - finishW) / 2.0;
  final double maxLeft = max(8.0, width - finishW - 8.0);
  final double clampedLeft = idealLeft.clamp(8.0, maxLeft);

  return Rect.fromLTWH(clampedLeft, clampedTop, finishW, finishH);
}

/// Continuously animates the active piece move at 60/120fps on a single VSync
/// [AnimationController] inside an isolated [RepaintBoundary], delivering
/// parabolic tile-by-tile hops, dynamic shadows, squash & stretch, jump sprite
/// synchronization, and a celebratory straight-across finish gate sequence.
class PieceMoveOverlay extends StatefulWidget {
  final ActivePieceMove move;
  final String animal;
  final Map<int, Offset> tileOffsets;
  final double tileSize;
  final double viewportWidth;
  final Rect? finishGateRect;
  final VoidCallback onComplete;

  const PieceMoveOverlay({
    super.key,
    required this.move,
    required this.animal,
    required this.tileOffsets,
    required this.tileSize,
    required this.viewportWidth,
    required this.finishGateRect,
    required this.onComplete,
  });

  @override
  State<PieceMoveOverlay> createState() => _PieceMoveOverlayState();
}

class _PieceMoveOverlayState extends State<PieceMoveOverlay>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  int _lastSoundHopIdx = -1;
  bool _completedNotified = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: widget.move.totalDurationMs),
    );
    _controller.addListener(_onTick);
    _controller.addStatusListener(_onStatus);
    _controller.forward();
  }

  @override
  void didUpdateWidget(covariant PieceMoveOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.move.moveId != widget.move.moveId) {
      _lastSoundHopIdx = -1;
      _completedNotified = false;
      _controller
        ..stop()
        ..duration = Duration(milliseconds: widget.move.totalDurationMs)
        ..reset()
        ..forward();
    }
  }

  void _onTick() {
    final move = widget.move;
    final double totalMs = move.totalDurationMs.toDouble();
    final double elapsedMs = _controller.value * totalMs;
    final double enterMs =
        move.isEnteringFromOffBoard ? move.enterDurationMs.toDouble() : 0.0;
    final int hopCount = move.hopCount;
    final double stepMs = move.stepDurationMs.toDouble();
    final double hopsTotalMs = hopCount * stepMs;

    if (hopCount > 0 && elapsedMs >= enterMs && elapsedMs < enterMs + hopsTotalMs) {
      final int hopIdx =
          ((elapsedMs - enterMs) ~/ stepMs).clamp(0, hopCount - 1);
      if (hopIdx > _lastSoundHopIdx) {
        _lastSoundHopIdx = hopIdx;
        SoundService.instance.play("hop");
      }
    }

    if (move.isFinishing && !move.finishSfxPlayed) {
      final double finishStartMs = enterMs + hopsTotalMs;
      if (elapsedMs >= finishStartMs) {
        final double u =
            ((elapsedMs - finishStartMs) / move.finishDurationMs).clamp(0.0, 1.0);
        if (u >= 0.21) {
          move.finishSfxPlayed = true;
          SoundService.instance.play("finish", haptic: true, heavyHaptic: true);
        }
      }
    }
  }

  void _onStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed && !_completedNotified) {
      _completedNotified = true;
      widget.onComplete();
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_onTick);
    _controller.removeStatusListener(_onStatus);
    _controller.dispose();
    super.dispose();
  }

  Offset _tileCenter(int tileIdx) {
    final off = widget.tileOffsets[tileIdx] ?? widget.tileOffsets[0] ?? Offset.zero;
    return off + Offset(widget.tileSize / 2.0, widget.tileSize / 2.0);
  }

  @override
  Widget build(BuildContext context) {
    final move = widget.move;
    final shop = Shop.instance;
    final jumpFrames = shop.getJumpFrames(widget.animal, move.stackValue);
    final goalImagePath = shop.getGoalImagePath(widget.animal);
    final double pieceSize = widget.tileSize - 4.0;

    return IgnorePointer(
      child: RepaintBoundary(
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) {
            final double totalMs = move.totalDurationMs.toDouble();
            final double elapsedMs = _controller.value * totalMs;
            final double enterMs =
                move.isEnteringFromOffBoard ? move.enterDurationMs.toDouble() : 0.0;
            final boardWaypoints = move.boardWaypoints;
            final int hopCount = move.hopCount;
            final double stepMs = move.stepDurationMs.toDouble();
            final double hopsTotalMs = hopCount * stepMs;
            final double finishStartMs = enterMs + hopsTotalMs;

            Offset groundCenter = boardWaypoints.isNotEmpty
                ? _tileCenter(boardWaypoints.first)
                : _tileCenter(0);
            double liftY = 0.0;
            double scaleX = 1.0;
            double scaleY = 1.0;
            double rotation = 0.0;
            double opacity = 1.0;
            double shadowStrength = 1.0;
            String spritePath = jumpFrames[0];

            // Optional hop takeoff ripple state
            Offset? takeoffRippleCenter;
            double takeoffRippleProgress = 0.0;

            // Optional finish celebration state
            bool inFinishPhase = false;
            double finishProgress = 0.0;
            Offset? finishGateCenter;

            if (move.isEnteringFromOffBoard && elapsedMs < enterMs) {
              // Stage 1: Crisp pop-in onto Start tile (0) before first hop
              final double u = (elapsedMs / enterMs).clamp(0.0, 1.0);
              final double popScale =
                  0.38 + 0.62 * Curves.easeOutBack.transform(u);
              groundCenter = _tileCenter(0);
              scaleX = popScale;
              scaleY = popScale;
              opacity = (u * 1.8).clamp(0.0, 1.0);
              shadowStrength = opacity;
              spritePath = jumpFrames[0];
            } else if (hopCount > 0 && elapsedMs < finishStartMs) {
              // Stage 2: Continuous 60fps parabolic hops tile-by-tile
              final double hopElapsed = elapsedMs - enterMs;
              final int hopIdx =
                  (hopElapsed ~/ stepMs).clamp(0, hopCount - 1);
              final double t =
                  ((hopElapsed - hopIdx * stepMs) / stepMs).clamp(0.0, 1.0);

              final Offset fromCenter = _tileCenter(boardWaypoints[hopIdx]);
              final Offset toCenter = _tileCenter(boardWaypoints[hopIdx + 1]);

              // Smooth S-curve along board surface
              final double easedT = Curves.easeInOutSine.transform(t);
              groundCenter = Offset.lerp(fromCenter, toCenter, easedT)!;

              // Parabolic jump lift
              final double arc = sin(pi * t);
              final double hopPeak =
                  widget.tileSize * (move.isBackDo ? 0.24 : 0.35);
              liftY = arc * hopPeak;

              // Organic squash on takeoff/landing + subtle stretch at apex
              if (t < 0.14) {
                final double sq = 1.0 - (t / 0.14);
                scaleX = 1.0 + 0.09 * sq;
                scaleY = 1.0 - 0.09 * sq;
              } else if (t > 0.86) {
                final double sq = (t - 0.86) / 0.14;
                final double bell = sin(pi * sq);
                scaleX = 1.0 + 0.08 * bell;
                scaleY = 1.0 - 0.08 * bell;
              } else {
                scaleX = 1.0 - 0.05 * arc;
                scaleY = 1.0 + 0.08 * arc;
              }

              // Subtle forward lean into horizontal motion
              final double dx = toCenter.dx - fromCenter.dx;
              if (dx.abs() > 1.0) {
                rotation = dx.sign * 0.075 * arc;
              }

              // Sync the 3 real jump sprite frames directly to hop arc phase
              if (t < 0.14 || t > 0.86) {
                spritePath = jumpFrames[0]; // grounded / crouch
              } else if (t < 0.30 || t > 0.70) {
                spritePath = jumpFrames[1]; // takeoff / descent
              } else {
                spritePath = jumpFrames[2]; // full apex jump
              }

              takeoffRippleCenter = fromCenter;
              takeoffRippleProgress = t;
            } else if (move.isFinishing) {
              // Stage 3: Celebratory straight-across Finish Gate sequence!
              inFinishPhase = true;
              finishProgress =
                  ((elapsedMs - finishStartMs) / move.finishDurationMs)
                      .clamp(0.0, 1.0);

              final Offset homeCenter = _tileCenter(0);
              finishGateCenter = widget.finishGateRect?.center ??
                  (homeCenter + Offset(0, widget.tileSize * 0.95));

              if (finishProgress < 0.40) {
                // 3a: Joyful leap straight down through the Finish Gate
                final double p = (finishProgress / 0.40).clamp(0.0, 1.0);
                final double easedP = Curves.easeOutCubic.transform(p);
                groundCenter =
                    Offset.lerp(homeCenter, finishGateCenter, easedP)!;
                liftY = sin(pi * p) * widget.tileSize * 0.44;

                if (p < 0.52) {
                  spritePath = jumpFrames[2];
                  final double s = 1.0 + 0.08 * sin(pi * p);
                  scaleX = 1.0 - 0.04 * sin(pi * p);
                  scaleY = s;
                } else {
                  // Transform into gold-medal victory sprite as we cross!
                  final double popU = ((p - 0.52) / 0.48).clamp(0.0, 1.0);
                  final double popScale =
                      1.0 + 0.24 * Curves.easeOutBack.transform(popU);
                  spritePath = goalImagePath;
                  scaleX = popScale;
                  scaleY = popScale;
                }
              } else if (finishProgress < 0.72) {
                // 3b: Proud medal hover & gentle cheer bounce at the Finish Gate
                final double p =
                    ((finishProgress - 0.40) / 0.32).clamp(0.0, 1.0);
                groundCenter = finishGateCenter;
                liftY = sin(pi * p) * widget.tileSize * 0.14;
                final double settle = 1.24 - 0.10 * Curves.easeInOutSine.transform(p);
                scaleX = settle;
                scaleY = settle;
                spritePath = goalImagePath;
              } else {
                // 3c: Graceful golden sparkle ascend & dissolve in place
                final double p =
                    ((finishProgress - 0.72) / 0.28).clamp(0.0, 1.0);
                final double easedP = Curves.easeInQuad.transform(p);
                groundCenter = finishGateCenter;
                liftY = widget.tileSize * 0.36 * easedP;
                final double shrink = 1.14 - 0.62 * easedP;
                scaleX = shrink;
                scaleY = shrink;
                opacity = (1.0 - easedP).clamp(0.0, 1.0);
                shadowStrength = opacity * 0.7;
                spritePath = goalImagePath;
              }
            } else {
              // Completed normal move final frame: exact match with static tile
              groundCenter = boardWaypoints.isNotEmpty
                  ? _tileCenter(boardWaypoints.last)
                  : _tileCenter(0);
              spritePath = jumpFrames[0];
            }

            final double pieceLeft = groundCenter.dx - pieceSize / 2.0;
            final double pieceTop = groundCenter.dy - pieceSize / 2.0 - liftY;
            final double normalizedLift =
                (liftY / max(1.0, widget.tileSize * 0.44)).clamp(0.0, 1.0);

            // Compute finish gate banner opacity during Stage 3
            double gateBannerOpacity = 0.0;
            if (inFinishPhase && widget.finishGateRect != null) {
              if (finishProgress < 0.14) {
                gateBannerOpacity = (finishProgress / 0.14).clamp(0.0, 1.0);
              } else if (finishProgress < 0.72) {
                gateBannerOpacity = 1.0;
              } else {
                gateBannerOpacity =
                    (1.0 - (finishProgress - 0.72) / 0.28).clamp(0.0, 1.0);
              }
            }

            // Compute floating "+N GOAL!" pill progress during Stage 3
            double goalBadgeOpacity = 0.0;
            double goalBadgeRise = 0.0;
            if (inFinishPhase && finishProgress >= 0.24) {
              final double b =
                  ((finishProgress - 0.24) / 0.74).clamp(0.0, 1.0);
              if (b < 0.18) {
                goalBadgeOpacity = (b / 0.18).clamp(0.0, 1.0);
              } else if (b < 0.68) {
                goalBadgeOpacity = 1.0;
              } else {
                goalBadgeOpacity =
                    (1.0 - (b - 0.68) / 0.32).clamp(0.0, 1.0);
              }
              goalBadgeRise = Curves.easeOutCubic.transform(b) * 28.0;
            }

            return Stack(
              clipBehavior: Clip.none,
              children: [
                // 1. Glowing Finish Gate Banner during finish celebration
                if (inFinishPhase &&
                    widget.finishGateRect != null &&
                    gateBannerOpacity > 0.01)
                  Positioned(
                    left: widget.finishGateRect!.left,
                    top: widget.finishGateRect!.top,
                    width: widget.finishGateRect!.width,
                    height: widget.finishGateRect!.height,
                    child: Opacity(
                      opacity: gateBannerOpacity,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.amberAccent
                                  .withValues(alpha: 0.45 * gateBannerOpacity),
                              blurRadius: 14,
                              spreadRadius: 1,
                            ),
                          ],
                        ),
                        child: Image.asset(
                          "assets/images/finish2.png",
                          fit: BoxFit.contain,
                          gaplessPlayback: true,
                        ),
                      ),
                    ),
                  ),

                // 2. Dynamic ground shadow, hop takeoff ripple, & golden starburst
                Positioned.fill(
                  child: CustomPaint(
                    painter: _PieceMotionEffectsPainter(
                      groundCenter: groundCenter,
                      pieceSize: pieceSize,
                      tileSize: widget.tileSize,
                      normalizedLift: normalizedLift,
                      shadowStrength: shadowStrength,
                      takeoffRippleCenter: takeoffRippleCenter,
                      takeoffRippleProgress: takeoffRippleProgress,
                      finishGateCenter: inFinishPhase ? finishGateCenter : null,
                      finishProgress: finishProgress,
                    ),
                  ),
                ),

                // 3. The smoothly hopping / celebrating piece itself
                Positioned(
                  left: pieceLeft,
                  top: pieceTop,
                  width: pieceSize,
                  height: pieceSize,
                  child: Opacity(
                    opacity: opacity,
                    child: Transform(
                      alignment: Alignment.bottomCenter,
                      transform: Matrix4.identity()
                        ..rotateZ(rotation)
                        ..scaleByDouble(scaleX, scaleY, 1.0, 1.0),
                      child: Image.asset(
                        spritePath,
                        width: pieceSize,
                        height: pieceSize,
                        fit: BoxFit.contain,
                        gaplessPlayback: true,
                      ),
                    ),
                  ),
                ),

                // 4. Floating "+N GOAL!" score callout guaranteed inside viewport margins
                if (inFinishPhase &&
                    finishGateCenter != null &&
                    goalBadgeOpacity > 0.01)
                  Positioned(
                    left: 8.0,
                    right: 8.0,
                    top: max(
                      8.0,
                      (widget.finishGateRect?.top ?? finishGateCenter.dy) -
                          24.0 -
                          goalBadgeRise,
                    ),
                    child: Align(
                      alignment: Alignment(
                        ((((finishGateCenter.dx - 8.0) /
                                        max(1.0, widget.viewportWidth - 16.0))
                                    .clamp(0.0, 1.0)) *
                                2.0) -
                            1.0,
                        0.0,
                      ),
                      child: Opacity(
                        opacity: goalBadgeOpacity,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [Color(0xFFFFD54F), Color(0xFFFFA000)],
                            ),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.9),
                              width: 1.2,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.35),
                                blurRadius: 6,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          child: Text(
                            "+${move.stackValue} GOAL!",
                            style: const TextStyle(
                              color: Color(0xFF1F2B34),
                              fontSize: 11,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0.4,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _PieceMotionEffectsPainter extends CustomPainter {
  final Offset groundCenter;
  final double pieceSize;
  final double tileSize;
  final double normalizedLift;
  final double shadowStrength;
  final Offset? takeoffRippleCenter;
  final double takeoffRippleProgress;
  final Offset? finishGateCenter;
  final double finishProgress;

  const _PieceMotionEffectsPainter({
    required this.groundCenter,
    required this.pieceSize,
    required this.tileSize,
    required this.normalizedLift,
    required this.shadowStrength,
    required this.takeoffRippleCenter,
    required this.takeoffRippleProgress,
    required this.finishGateCenter,
    required this.finishProgress,
  });

  @override
  void paint(Canvas canvas, Size size) {
    // 1. Subtle takeoff ripple on the tile just bounced off
    if (takeoffRippleCenter != null &&
        takeoffRippleProgress > 0.0 &&
        takeoffRippleProgress < 0.85) {
      final double u = (takeoffRippleProgress / 0.85).clamp(0.0, 1.0);
      final double eased = Curves.easeOutQuad.transform(u);
      final double radius = tileSize * (0.20 + 0.34 * eased);
      final paint = Paint()
        ..color = Colors.white.withValues(alpha: (1.0 - eased) * 0.35)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0 * (1.0 - eased * 0.5);
      canvas.drawCircle(takeoffRippleCenter!, radius, paint);
    }

    // 2. Ground shadow beneath moving piece (shrinks & softens as piece rises)
    if (shadowStrength > 0.02) {
      final double shadowW = pieceSize * (0.64 - 0.24 * normalizedLift);
      final double shadowH = pieceSize * (0.18 - 0.06 * normalizedLift);
      final double shadowAlpha =
          ((0.30 - 0.16 * normalizedLift) * shadowStrength).clamp(0.0, 0.35);
      final shadowRect = Rect.fromCenter(
        center: Offset(groundCenter.dx, groundCenter.dy + pieceSize * 0.36),
        width: shadowW,
        height: shadowH,
      );
      canvas.drawOval(
        shadowRect,
        Paint()..color = Colors.black.withValues(alpha: shadowAlpha),
      );
    }

    // 3. Golden Finish Line halo + radiating starburst sparkles
    if (finishGateCenter != null && finishProgress >= 0.22) {
      final double burstU = ((finishProgress - 0.22) / 0.74).clamp(0.0, 1.0);
      final double eased = Curves.easeOutCubic.transform(burstU);
      final double fade = (1.0 - burstU).clamp(0.0, 1.0);

      // Soft warm radial aura behind medal animal
      final double auraAlpha = finishProgress < 0.72
          ? (sin(pi * min(1.0, burstU * 1.15)) * 0.38).clamp(0.0, 0.38)
          : fade * 0.35;
      if (auraAlpha > 0.01) {
        final auraRadius = tileSize * (0.55 + 0.35 * eased);
        final auraPaint = Paint()
          ..shader = RadialGradient(
            colors: [
              const Color(0xFFFFE57F).withValues(alpha: auraAlpha),
              const Color(0xFFFFD740).withValues(alpha: auraAlpha * 0.35),
              const Color(0xFFFFD740).withValues(alpha: 0.0),
            ],
          ).createShader(
            Rect.fromCircle(center: finishGateCenter!, radius: auraRadius),
          );
        canvas.drawCircle(finishGateCenter!, auraRadius, auraPaint);
      }

      // Expanding golden celebration ring
      final ringPaint = Paint()
        ..color = const Color(0xFFFFD740).withValues(alpha: fade * 0.75)
        ..style = PaintingStyle.stroke
        ..strokeWidth = max(1.0, 3.0 * fade);
      canvas.drawCircle(
        finishGateCenter!,
        tileSize * (0.28 + 0.92 * eased),
        ringPaint,
      );

      // 10 crisp radiating 4-point sparkles
      const int sparkleCount = 10;
      const List<Color> sparkleColors = [
        Color(0xFFFFD740),
        Color(0xFFFFFFFF),
        Color(0xFF80D8FF),
        Color(0xFFFFE57F),
        Color(0xFF69F0AE),
      ];
      for (int i = 0; i < sparkleCount; i++) {
        final double angle =
            (i * 2.0 * pi / sparkleCount) - pi / 2.0 + (i.isEven ? 0.1 : -0.1);
        final double speedMul = i.isEven ? 1.05 : 0.78;
        final double dist = tileSize * (0.18 + 1.02 * eased * speedMul);
        final Offset pos = finishGateCenter! +
            Offset(cos(angle) * dist, sin(angle) * dist - burstU * 10.0);
        final double starSize =
            (i.isEven ? 6.5 : 4.5) * (0.55 + 0.45 * sin(pi * burstU));
        final paint = Paint()
          ..color =
              sparkleColors[i % sparkleColors.length].withValues(alpha: fade * 0.95);
        _drawFourPointStar(canvas, pos, starSize, angle * 0.5, paint);
      }
    }
  }

  void _drawFourPointStar(
    Canvas canvas,
    Offset center,
    double radius,
    double rotation,
    Paint paint,
  ) {
    if (radius <= 0.5) return;
    final double inner = radius * 0.36;
    final path = Path();
    for (int i = 0; i < 8; i++) {
      final double r = i.isEven ? radius : inner;
      final double a = rotation + i * pi / 4.0;
      final double x = center.dx + cos(a) * r;
      final double y = center.dy + sin(a) * r;
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    path.close();
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _PieceMotionEffectsPainter oldDelegate) => true;
}

/// Non-blocking micro-burst played right on a destination tile when a piece
/// lands (gentle ice ripple for normal landing, mint pulse for stack, coral/gold
/// burst for capture). Runs cleanly on its own [AnimationController] with zero
/// stray timers.
class LandingEffectOverlay extends StatefulWidget {
  final LandingEffect effect;
  final Offset tileCenter;
  final double tileSize;

  const LandingEffectOverlay({
    super.key,
    required this.effect,
    required this.tileCenter,
    required this.tileSize,
  });

  @override
  State<LandingEffectOverlay> createState() => _LandingEffectOverlayState();
}

class _LandingEffectOverlayState extends State<LandingEffectOverlay>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: Duration(
        milliseconds: widget.effect.isCapture
            ? 420
            : (widget.effect.isStack ? 380 : 280),
      ),
    )..forward();
  }

  @override
  void didUpdateWidget(covariant LandingEffectOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.effect.id != widget.effect.id) {
      _controller
        ..stop()
        ..duration = Duration(
          milliseconds: widget.effect.isCapture
              ? 420
              : (widget.effect.isStack ? 380 : 280),
        )
        ..reset()
        ..forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: RepaintBoundary(
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) {
            if (_controller.isCompleted) {
              return const SizedBox.shrink();
            }
            return CustomPaint(
              painter: _LandingBurstPainter(
                center: widget.tileCenter,
                tileSize: widget.tileSize,
                progress: _controller.value,
                isCapture: widget.effect.isCapture,
                isStack: widget.effect.isStack,
              ),
            );
          },
        ),
      ),
    );
  }
}

class _LandingBurstPainter extends CustomPainter {
  final Offset center;
  final double tileSize;
  final double progress;
  final bool isCapture;
  final bool isStack;

  const _LandingBurstPainter({
    required this.center,
    required this.tileSize,
    required this.progress,
    required this.isCapture,
    required this.isStack,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final double eased = Curves.easeOutCubic.transform(progress);
    final double fade = (1.0 - progress).clamp(0.0, 1.0);

    final Color primaryColor = isCapture
        ? const Color(0xFFFF5252)
        : (isStack ? const Color(0xFF69F0AE) : const Color(0xFF80D8FF));
    final Color secondaryColor = isCapture
        ? const Color(0xFFFFD740)
        : (isStack ? const Color(0xFF40C4FF) : Colors.white);

    // Expanding primary shockwave ring
    final double ringRadius =
        tileSize * (0.28 + (isCapture ? 0.72 : (isStack ? 0.62 : 0.44)) * eased);
    final ringPaint = Paint()
      ..color = primaryColor.withValues(alpha: fade * (isCapture ? 0.85 : 0.62))
      ..style = PaintingStyle.stroke
      ..strokeWidth = max(1.0, (isCapture ? 3.5 : 2.4) * fade);
    canvas.drawCircle(center, ringRadius, ringPaint);

    // Secondary inner ring & radial burst dots for captures and stacks
    if (isCapture || isStack) {
      final innerPaint = Paint()
        ..color = secondaryColor.withValues(alpha: fade * 0.65)
        ..style = PaintingStyle.stroke
        ..strokeWidth = max(1.0, 2.0 * fade);
      canvas.drawCircle(
        center,
        tileSize * (0.18 + 0.44 * eased),
        innerPaint,
      );

      final int count = isCapture ? 8 : 6;
      for (int i = 0; i < count; i++) {
        final double angle = i * 2.0 * pi / count + 0.25;
        final double dist = tileSize * (0.20 + 0.65 * eased);
        final Offset pos =
            center + Offset(cos(angle) * dist, sin(angle) * dist);
        final double dotRadius = (isCapture ? 3.6 : 2.8) * fade;
        canvas.drawCircle(
          pos,
          dotRadius,
          Paint()
            ..color = (i.isEven ? primaryColor : secondaryColor)
                .withValues(alpha: fade * 0.9),
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _LandingBurstPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.center != center ||
      oldDelegate.isCapture != isCapture ||
      oldDelegate.isStack != isStack;
}
