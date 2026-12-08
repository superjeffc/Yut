import 'dart:math';
import 'package:flutter/material.dart';
import '../domain/game_controller.dart';

class MovePathPreviewPainter extends CustomPainter {
  final Map<int, Offset> tileOffsets;
  final Map<int, MovePreviewInfo> previews;
  final double tileSize;
  final Offset? finishTargetCenter;

  const MovePathPreviewPainter({
    required this.tileOffsets,
    required this.previews,
    required this.tileSize,
    this.finishTargetCenter,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (previews.isEmpty) return;

    for (final preview in previews.values) {
      if (preview.pathTiles.length < 2) continue;

      final Color lineColor = preview.willCapture
          ? const Color(0xFFFF5252)
          : (preview.isFinish
              ? const Color(0xFFFFD740)
              : (preview.isShortcut
                  ? const Color(0xFF69F0AE)
                  : const Color(0xFF40C4FF)));

      final paint = Paint()
        ..color = lineColor.withValues(alpha: 0.85)
        ..strokeWidth = 3.2
        ..strokeCap = StrokeCap.round
        ..style = PaintingStyle.stroke;

      final dotPaint = Paint()
        ..color = lineColor.withValues(alpha: 0.9)
        ..style = PaintingStyle.fill;

      for (int i = 0; i < preview.pathTiles.length - 1; i++) {
        final aIdx = preview.pathTiles[i];
        final bIdx = preview.pathTiles[i + 1];
        final aOff = tileOffsets[aIdx];
        if (aOff == null) continue;

        final Offset start = aOff + Offset(tileSize / 2, tileSize / 2);
        Offset? end;

        if (bIdx == 32) {
          if (finishTargetCenter != null) {
            end = finishTargetCenter;
          } else if (tileOffsets.containsKey(0)) {
            end = tileOffsets[0]! + Offset(tileSize / 2, tileSize * 1.55);
          }
        } else {
          final bOff = tileOffsets[bIdx];
          if (bOff != null) {
            end = bOff + Offset(tileSize / 2, tileSize / 2);
          }
        }

        if (end == null) continue;
        _drawDashedLine(canvas, start, end, paint);

        // Draw subtle waypoint bead on intermediate tiles for crisp route clarity
        if (i > 0) {
          canvas.drawCircle(start, 3.2, dotPaint);
        }
      }
    }
  }

  void _drawDashedLine(Canvas canvas, Offset p1, Offset p2, Paint paint) {
    final dx = p2.dx - p1.dx;
    final dy = p2.dy - p1.dy;
    final distance = sqrt(dx * dx + dy * dy);
    if (distance < 4) return;

    const double dashLength = 7;
    const double gapLength = 5;
    final double ux = dx / distance;
    final double uy = dy / distance;

    double current = 0;
    while (current < distance) {
      final double end = min(current + dashLength, distance);
      canvas.drawLine(
        Offset(p1.dx + ux * current, p1.dy + uy * current),
        Offset(p1.dx + ux * end, p1.dy + uy * end),
        paint,
      );
      current += dashLength + gapLength;
    }
  }

  @override
  bool shouldRepaint(covariant MovePathPreviewPainter oldDelegate) {
    return oldDelegate.previews != previews ||
        oldDelegate.tileOffsets != tileOffsets ||
        oldDelegate.tileSize != tileSize ||
        oldDelegate.finishTargetCenter != finishTargetCenter;
  }
}
