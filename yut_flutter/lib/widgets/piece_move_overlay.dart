import 'dart:math';
import 'package:flutter/material.dart';
import '../domain/game_controller.dart';
import '../domain/shop.dart';
import '../domain/sound_service.dart';

/// Shared geometry helper so the interactive FINISH button, dashed path preview,
/// and celebratory finish animation all align cleanly with Start tile (0)
/// with generous separation from the board and bottom HUD on every viewport:
/// - Portrait / tablet / square viewports: cleanly below tile (0) with clear gap.
/// - Wide desktop / landscape viewports: cleanly to the right of tile (0),
///   vertically centered on it with generous horizontal spacing.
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
  final double desiredGapV = (tileSize * 0.36).clamp(16.0, 24.0);
  final double desiredGapH = (tileSize * 0.45).clamp(22.0, 40.0);
  final double idealTop = startOff.dy + tileSize + desiredGapV;
  final double maxTop = height - bottomReserve - finishH - 4.0;

  // On desktop / landscape where vertical margin below tile 0 is tight,
  // place the Finish Gate cleanly to the right of tile 0 with generous
  // separation from the board.
  if (idealTop > maxTop) {
    final double rightLeft = startOff.dx + tileSize + desiredGapH;
    if (rightLeft + finishW <= width - 8.0) {
      final double alignedTop = (startOff.dy + (tileSize - finishH) / 2.0)
          .clamp(8.0, max(8.0, maxTop));
      return Rect.fromLTWH(rightLeft, alignedTop, finishW, finishH);
    }
    final double compactRightLeft = startOff.dx + tileSize + 16.0;
    if (compactRightLeft + finishW <= width - 8.0) {
      final double alignedTop = (startOff.dy + (tileSize - finishH) / 2.0)
          .clamp(8.0, max(8.0, maxTop));
      return Rect.fromLTWH(compactRightLeft, alignedTop, finishW, finishH);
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
      animationBehavior: AnimationBehavior.preserve,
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

            // Optional hop takeoff / touchdown ripple & airborne motion trail
            Offset? stepRingCenter;
            double stepRingProgress = 0.0;
            bool stepRingIsTouchdown = false;
            final List<Offset> trailCenters = <Offset>[];

            // Optional finish celebration state
            bool inFinishPhase = false;
            double finishProgress = 0.0;
            Offset? finishGateCenter;

            if (move.isEnteringFromOffBoard && elapsedMs < enterMs) {
              // Stage 1: Crisp bouncy pop-in onto Start tile (0) before first hop
              final double u = (elapsedMs / enterMs).clamp(0.0, 1.0);
              final double popScale =
                  0.30 + 0.70 * Curves.easeOutBack.transform(u);
              groundCenter = _tileCenter(0);
              scaleX = popScale;
              scaleY = popScale;
              opacity = (u * 2.0).clamp(0.0, 1.0);
              shadowStrength = opacity;
              spritePath = jumpFrames[0];
              stepRingCenter = groundCenter;
              stepRingProgress = u;
              stepRingIsTouchdown = true;
            } else if (hopCount > 0 && elapsedMs < finishStartMs) {
              // Stage 2: Continuous 60fps 2.5D parabolic hops with camera-zoom
              // pop, glowing motion trail, and elastic touchdown beat on every tile
              final double hopElapsed = elapsedMs - enterMs;
              final int hopIdx =
                  (hopElapsed ~/ stepMs).clamp(0, hopCount - 1);
              final double t =
                  ((hopElapsed - hopIdx * stepMs) / stepMs).clamp(0.0, 1.0);

              final Offset fromCenter = _tileCenter(boardWaypoints[hopIdx]);
              final Offset toCenter = _tileCenter(boardWaypoints[hopIdx + 1]);
              final double dx = toCenter.dx - fromCenter.dx;
              final double dy = toCenter.dy - fromCenter.dy;
              final bool isVerticalHop = dx.abs() <= 1.0 && dy.abs() > 1.0;
              final double waddleSign = hopIdx.isEven ? 1.0 : -1.0;

              const double airFraction = 0.78;
              final double hopPeak =
                  widget.tileSize * (move.isBackDo ? 0.40 : 0.62);

              if (t < airFraction) {
                // 2a: Airborne leap with 2.5D camera zoom + parabolic arc
                final double a = (t / airFraction).clamp(0.0, 1.0);
                final double easedA = Curves.easeInOutQuad.transform(a);
                final double arc = sin(pi * a);

                // Subtle lateral bounce curve on vertical moves so straight-up /
                // straight-down edges arc visibly instead of sliding on a ruler
                final double lateralOffset =
                    isVerticalHop ? waddleSign * 4.0 * arc : 0.0;
                groundCenter = Offset.lerp(fromCenter, toCenter, easedA)! +
                    Offset(lateralOffset, 0.0);
                liftY = arc * hopPeak;

                // Unmistakable 2.5D zoom toward the top-down camera at hop apex
                final double cameraZoom =
                    1.0 + (move.isBackDo ? 0.18 : 0.28) * arc;
                scaleX = cameraZoom * (1.0 - 0.06 * arc);
                scaleY = cameraZoom * (1.0 + 0.10 * arc);

                // Forward lean on horizontal/diagonal hops; lively waddle on vertical hops
                rotation = isVerticalHop
                    ? waddleSign * 0.10 * arc
                    : (dx.abs() > 1.0 ? dx.sign * 0.11 * arc : 0.0);

                // Sync real animal jump frames
                spritePath = (a < 0.18 || a > 0.84)
                    ? jumpFrames[1]
                    : jumpFrames[2];

                // Compute 3 soft trailing positions along the exact parabolic arc
                for (int k = 1; k <= 3; k++) {
                  final double pastA = a - k * 0.12;
                  if (pastA > 0.02) {
                    final double pastEased =
                        Curves.easeInOutQuad.transform(pastA);
                    final double pastArc = sin(pi * pastA);
                    final double pastLat =
                        isVerticalHop ? waddleSign * 4.0 * pastArc : 0.0;
                    final Offset pastGround =
                        Offset.lerp(fromCenter, toCenter, pastEased)! +
                            Offset(pastLat, 0.0);
                    trailCenters.add(
                      Offset(pastGround.dx, pastGround.dy - pastArc * hopPeak),
                    );
                  }
                }

                stepRingCenter = fromCenter;
                stepRingProgress = a;
                stepRingIsTouchdown = false;
              } else {
                // 2b: Crisp tactile touchdown & elastic squash on the tile
                final double land =
                    ((t - airFraction) / (1.0 - airFraction)).clamp(0.0, 1.0);
                final double squash = sin(pi * land);
                groundCenter = toCenter;
                liftY = 0.0;
                scaleX = 1.0 + 0.18 * squash;
                scaleY = 1.0 - 0.17 * squash;
                rotation = 0.0;
                spritePath = jumpFrames[0];

                stepRingCenter = toCenter;
                stepRingProgress = land;
                stepRingIsTouchdown = true;
              }
            } else if (move.isFinishing) {
              // Stage 3: Celebratory straight-across Finish Gate sequence!
              inFinishPhase = true;
              finishProgress =
                  ((elapsedMs - finishStartMs) / move.finishDurationMs)
                      .clamp(0.0, 1.0);

              final Offset homeCenter = _tileCenter(0);
              finishGateCenter = widget.finishGateRect?.center ??
                  (homeCenter + Offset(0, widget.tileSize * 0.95));

              if (finishProgress < 0.36) {
                // 3a: Big triumphant leap straight through the Finish Gate
                final double p = (finishProgress / 0.36).clamp(0.0, 1.0);
                final double easedP = Curves.easeOutCubic.transform(p);
                final double arc = sin(pi * p);
                groundCenter =
                    Offset.lerp(homeCenter, finishGateCenter, easedP)!;
                liftY = arc * widget.tileSize * 0.68;

                // Golden trail dots behind finish leap
                for (int k = 1; k <= 3; k++) {
                  final double pastP = p - k * 0.11;
                  if (pastP > 0.02) {
                    final Offset pg = Offset.lerp(
                      homeCenter,
                      finishGateCenter,
                      Curves.easeOutCubic.transform(pastP),
                    )!;
                    trailCenters.add(
                      Offset(pg.dx, pg.dy - sin(pi * pastP) * widget.tileSize * 0.68),
                    );
                  }
                }

                if (p < 0.50) {
                  spritePath = jumpFrames[2];
                  final double zoom = 1.0 + 0.32 * arc;
                  scaleX = zoom * 0.96;
                  scaleY = zoom * 1.06;
                } else {
                  // Transform into gold-medal victory sprite as we cross!
                  final double popU = ((p - 0.50) / 0.50).clamp(0.0, 1.0);
                  final double popScale =
                      1.0 + 0.32 * Curves.easeOutBack.transform(popU);
                  spritePath = goalImagePath;
                  scaleX = popScale;
                  scaleY = popScale;
                }
              } else if (finishProgress < 0.74) {
                // 3b: Proud medal double-cheer bounce right at the Finish Gate
                final double p =
                    ((finishProgress - 0.36) / 0.38).clamp(0.0, 1.0);
                groundCenter = finishGateCenter;
                final double bounce = sin(2.0 * pi * p).abs();
                liftY = bounce * widget.tileSize * 0.22;
                final double settle =
                    1.30 - 0.12 * Curves.easeInOutSine.transform(p);
                scaleX = settle;
                scaleY = settle;
                rotation = sin(2.0 * pi * p) * 0.08;
                spritePath = goalImagePath;
              } else {
                // 3c: Graceful golden sparkle ascend & dissolve in place
                final double p =
                    ((finishProgress - 0.74) / 0.26).clamp(0.0, 1.0);
                final double easedP = Curves.easeInQuad.transform(p);
                groundCenter = finishGateCenter;
                liftY = widget.tileSize * 0.42 * easedP;
                final double shrink = 1.18 - 0.66 * easedP;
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
                (liftY / max(1.0, widget.tileSize * 0.65)).clamp(0.0, 1.0);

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

                // 2. Dynamic ground shadow, hop trail, tile step glow, & golden starburst
                Positioned.fill(
                  child: CustomPaint(
                    painter: _PieceMotionEffectsPainter(
                      groundCenter: groundCenter,
                      pieceSize: pieceSize,
                      tileSize: widget.tileSize,
                      normalizedLift: normalizedLift,
                      shadowStrength: shadowStrength,
                      stepRingCenter: stepRingCenter,
                      stepRingProgress: stepRingProgress,
                      stepRingIsTouchdown: stepRingIsTouchdown,
                      trailCenters: trailCenters,
                      isFinishTrail: inFinishPhase,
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
  final Offset? stepRingCenter;
  final double stepRingProgress;
  final bool stepRingIsTouchdown;
  final List<Offset> trailCenters;
  final bool isFinishTrail;
  final Offset? finishGateCenter;
  final double finishProgress;

  const _PieceMotionEffectsPainter({
    required this.groundCenter,
    required this.pieceSize,
    required this.tileSize,
    required this.normalizedLift,
    required this.shadowStrength,
    required this.stepRingCenter,
    required this.stepRingProgress,
    required this.stepRingIsTouchdown,
    required this.trailCenters,
    required this.isFinishTrail,
    required this.finishGateCenter,
    required this.finishProgress,
  });

  @override
  void paint(Canvas canvas, Size size) {
    // 1. Tile step ring (subtle takeoff puff or crisp glowing touchdown ring)
    if (stepRingCenter != null &&
        stepRingProgress > 0.0 &&
        stepRingProgress < 0.95) {
      final double u = (stepRingProgress / 0.95).clamp(0.0, 1.0);
      final double eased = Curves.easeOutQuad.transform(u);
      final double radius = tileSize *
          (stepRingIsTouchdown ? (0.28 + 0.36 * eased) : (0.20 + 0.30 * eased));
      final Color ringColor =
          stepRingIsTouchdown ? const Color(0xFF80D8FF) : Colors.white;
      final paint = Paint()
        ..color = ringColor.withValues(
            alpha: (1.0 - eased) * (stepRingIsTouchdown ? 0.65 : 0.35))
        ..style = PaintingStyle.stroke
        ..strokeWidth = (stepRingIsTouchdown ? 2.8 : 2.0) * (1.0 - eased * 0.45);
      canvas.drawCircle(stepRingCenter!, radius, paint);
    }

    // 2. Ground shadow beneath moving piece (visibly separates as piece leaps)
    if (shadowStrength > 0.02) {
      final double shadowW = pieceSize * (0.72 - 0.30 * normalizedLift);
      final double shadowH = pieceSize * (0.22 - 0.08 * normalizedLift);
      final double shadowAlpha =
          ((0.36 - 0.18 * normalizedLift) * shadowStrength).clamp(0.0, 0.40);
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

    // 3. Soft airborne arc trail dots so every jump trajectory reads clearly
    if (trailCenters.isNotEmpty) {
      final Color trailColor =
          isFinishTrail ? const Color(0xFFFFD740) : const Color(0xFF80D8FF);
      for (int i = 0; i < trailCenters.length; i++) {
        final double decay = (1.0 - (i + 1) / (trailCenters.length + 1));
        final double dotR = max(2.2, tileSize * 0.095 * decay);
        canvas.drawCircle(
          trailCenters[i],
          dotR,
          Paint()..color = trailColor.withValues(alpha: 0.48 * decay),
        );
      }
    }

    // 4. Golden Finish Line halo + 12 radiating starburst sparkles
    if (finishGateCenter != null && finishProgress >= 0.18) {
      final double burstU = ((finishProgress - 0.18) / 0.78).clamp(0.0, 1.0);
      final double eased = Curves.easeOutCubic.transform(burstU);
      final double fade = (1.0 - burstU).clamp(0.0, 1.0);

      // Soft warm radial aura behind medal animal
      final double auraAlpha = finishProgress < 0.74
          ? (sin(pi * min(1.0, burstU * 1.12)) * 0.45).clamp(0.0, 0.45)
          : fade * 0.40;
      if (auraAlpha > 0.01) {
        final auraRadius = tileSize * (0.65 + 0.42 * eased);
        final auraPaint = Paint()
          ..shader = RadialGradient(
            colors: [
              const Color(0xFFFFE57F).withValues(alpha: auraAlpha),
              const Color(0xFFFFD740).withValues(alpha: auraAlpha * 0.38),
              const Color(0xFFFFD740).withValues(alpha: 0.0),
            ],
          ).createShader(
            Rect.fromCircle(center: finishGateCenter!, radius: auraRadius),
          );
        canvas.drawCircle(finishGateCenter!, auraRadius, auraPaint);
      }

      // Expanding golden celebration ring
      final ringPaint = Paint()
        ..color = const Color(0xFFFFD740).withValues(alpha: fade * 0.85)
        ..style = PaintingStyle.stroke
        ..strokeWidth = max(1.0, 3.4 * fade);
      canvas.drawCircle(
        finishGateCenter!,
        tileSize * (0.30 + 1.05 * eased),
        ringPaint,
      );

      // 12 crisp radiating 4-point sparkles
      const int sparkleCount = 12;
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
        final double speedMul = i.isEven ? 1.12 : 0.82;
        final double dist = tileSize * (0.22 + 1.15 * eased * speedMul);
        final Offset pos = finishGateCenter! +
            Offset(cos(angle) * dist, sin(angle) * dist - burstU * 12.0);
        final double starSize =
            (i.isEven ? 7.5 : 5.0) * (0.55 + 0.45 * sin(pi * burstU));
        final paint = Paint()
          ..color =
              sparkleColors[i % sparkleColors.length].withValues(alpha: fade * 0.96);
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
      animationBehavior: AnimationBehavior.preserve,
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
