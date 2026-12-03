import 'dart:math';
import 'package:flutter/material.dart';
import '../domain/game_controller.dart';

class MovePathPreviewPainter extends CustomPainter {
  final Map<int, Offset> tileOffsets;
  final Map<int, MovePreviewInfo> previews;
  final double tileSize;

  const MovePathPreviewPainter({
    required this.tileOffsets,
    required this.previews,
    required this.tileSize,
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

      for (int i = 0; i < preview.pathTiles.length - 1; i++) {
        final aIdx = preview.pathTiles[i];
        final bIdx = preview.pathTiles[i + 1];
        final aOff = tileOffsets[aIdx];
        Offset? bOff = tileOffsets[bIdx];

        // If heading to finish (32), point below Start tile (0)
        if (bIdx == 32 && tileOffsets.containsKey(0)) {
          bOff = tileOffsets[0]! + Offset(0, tileSize * 1.15);
        }

        if (aOff == null || bOff == null) continue;

        final start = aOff + Offset(tileSize / 2, tileSize / 2);
        final end = bOff + Offset(tileSize / 2, tileSize / 2);
        _drawDashedLine(canvas, start, end, paint);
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
        oldDelegate.tileSize != tileSize;
  }
}
