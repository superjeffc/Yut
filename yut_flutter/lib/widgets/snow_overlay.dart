import 'dart:math';
import 'package:flutter/material.dart';

class SnowOverlay extends StatefulWidget {
  final int flakeCount;
  const SnowOverlay({super.key, this.flakeCount = 40});

  @override
  State<SnowOverlay> createState() => _SnowOverlayState();
}

class _SnowOverlayState extends State<SnowOverlay>
    with SingleTickerProviderStateMixin {
  late AnimationController _ticker;
  final List<_Snowflake> _snowflakes = [];
  final Random _rand = Random();
  final double _snowHeight = 800;
  final double _snowWidth = 600;

  @override
  void initState() {
    super.initState();
    for (int i = 0; i < widget.flakeCount; i++) {
      _snowflakes.add(
        _Snowflake(
          x: _rand.nextDouble() * _snowWidth,
          y: _rand.nextDouble() * _snowHeight,
          speed: 25 + _rand.nextDouble() * 40,
          radius: 1.5 + _rand.nextDouble() * 3,
        ),
      );
    }
    _ticker = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 10),
    )
      ..addListener(_advance)
      ..repeat();
  }

  void _advance() {
    for (final flake in _snowflakes) {
      flake.y += flake.speed * 0.016;
      if (flake.y > _snowHeight) {
        flake.y = -10;
        flake.x = _rand.nextDouble() * _snowWidth;
      }
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: IgnorePointer(
        child: AnimatedBuilder(
          animation: _ticker,
          builder: (_, __) => CustomPaint(
            painter: _SnowPainter(_snowflakes, _snowWidth, _snowHeight),
          ),
        ),
      ),
    );
  }
}

class _SnowPainter extends CustomPainter {
  final List<_Snowflake> flakes;
  final double width;
  final double height;

  _SnowPainter(this.flakes, this.width, this.height);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = Colors.white.withValues(alpha: 0.85);
    final double scaleX = size.width / width;
    final double scaleY = size.height / height;

    for (final flake in flakes) {
      canvas.drawCircle(
        Offset(flake.x * scaleX, flake.y * scaleY),
        flake.radius,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}

class _Snowflake {
  double x;
  double y;
  double speed;
  double radius;
  _Snowflake({
    required this.x,
    required this.y,
    required this.speed,
    required this.radius,
  });
}
