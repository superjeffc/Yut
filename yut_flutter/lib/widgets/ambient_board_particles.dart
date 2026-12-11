import 'dart:math';
import 'package:flutter/material.dart';
import '../domain/shop.dart';

/// Lightweight RepaintBoundary-isolated ambient particle overlay for themed
/// Yut game boards (drifting sakura petals, bamboo leaves, autumn maple leaves,
/// twinkling night stars, and shimmering aurora dust).
class AmbientBoardParticles extends StatefulWidget {
  final BoardParticleStyle style;

  const AmbientBoardParticles({super.key, required this.style});

  @override
  State<AmbientBoardParticles> createState() => _AmbientBoardParticlesState();
}

class _AmbientBoardParticlesState extends State<AmbientBoardParticles>
    with SingleTickerProviderStateMixin {
  AnimationController? _ticker;
  final List<_BoardParticle> _particles = [];
  final Random _rand = Random(42);
  double _elapsed = 0.0;

  static const double _spaceW = 600.0;
  static const double _spaceH = 800.0;

  @override
  void initState() {
    super.initState();
    _configure();
  }

  @override
  void didUpdateWidget(covariant AmbientBoardParticles oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.style != widget.style) {
      _configure();
    }
  }

  void _configure() {
    _particles.clear();
    if (widget.style == BoardParticleStyle.none) {
      _ticker?.stop();
      return;
    }

    final int count = switch (widget.style) {
      BoardParticleStyle.stars => 26,
      BoardParticleStyle.aurora => 24,
      BoardParticleStyle.petals => 20,
      BoardParticleStyle.autumnLeaves => 18,
      BoardParticleStyle.bamboo => 16,
      BoardParticleStyle.none => 0,
    };

    for (int i = 0; i < count; i++) {
      _particles.add(_makeParticle(randomY: true));
    }

    _ticker ??= AnimationController(
      vsync: this,
      duration: const Duration(seconds: 12),
    )..addListener(_advance);

    if (!_ticker!.isAnimating) {
      _ticker!.repeat();
    }
  }

  _BoardParticle _makeParticle({required bool randomY}) {
    final bool isTwinkle = widget.style == BoardParticleStyle.stars ||
        widget.style == BoardParticleStyle.aurora;
    return _BoardParticle(
      x: _rand.nextDouble() * _spaceW,
      y: randomY ? _rand.nextDouble() * _spaceH : -18.0,
      speedY: isTwinkle
          ? (4.0 + _rand.nextDouble() * 8.0)
          : (16.0 + _rand.nextDouble() * 24.0),
      driftX: isTwinkle
          ? (-4.0 + _rand.nextDouble() * 8.0)
          : (-10.0 + _rand.nextDouble() * 22.0),
      size: isTwinkle
          ? (1.6 + _rand.nextDouble() * 2.4)
          : (4.5 + _rand.nextDouble() * 4.5),
      phase: _rand.nextDouble() * pi * 2,
      spinSpeed: -1.4 + _rand.nextDouble() * 2.8,
      tintIndex: _rand.nextInt(3),
    );
  }

  void _advance() {
    _elapsed += 0.016;
    for (final p in _particles) {
      p.y += p.speedY * 0.016;
      p.x += (p.driftX + sin(_elapsed * 1.4 + p.phase) * 9.0) * 0.016;
      p.angle += p.spinSpeed * 0.016;

      if (p.y > _spaceH + 20) {
        p.y = -18;
        p.x = _rand.nextDouble() * _spaceW;
      }
      if (p.x < -20) p.x = _spaceW + 18;
      if (p.x > _spaceW + 20) p.x = -18;
    }
  }

  @override
  void dispose() {
    _ticker?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.style == BoardParticleStyle.none || _ticker == null) {
      return const SizedBox.shrink();
    }

    return RepaintBoundary(
      child: IgnorePointer(
        child: AnimatedBuilder(
          animation: _ticker!,
          builder: (_, _) => CustomPaint(
            painter: _AmbientParticlePainter(
              particles: _particles,
              style: widget.style,
              elapsed: _elapsed,
              spaceW: _spaceW,
              spaceH: _spaceH,
            ),
          ),
        ),
      ),
    );
  }
}

class _AmbientParticlePainter extends CustomPainter {
  final List<_BoardParticle> particles;
  final BoardParticleStyle style;
  final double elapsed;
  final double spaceW;
  final double spaceH;

  _AmbientParticlePainter({
    required this.particles,
    required this.style,
    required this.elapsed,
    required this.spaceW,
    required this.spaceH,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final double sx = size.width / spaceW;
    final double sy = size.height / spaceH;
    final paint = Paint()..style = PaintingStyle.fill;

    for (final p in particles) {
      final double px = p.x * sx;
      final double py = p.y * sy;

      switch (style) {
        case BoardParticleStyle.petals:
          final colors = const [
            Color(0xFFF7B2C4),
            Color(0xFFFBD0DC),
            Color(0xFFEDA0B6),
          ];
          paint.color = colors[p.tintIndex].withValues(alpha: 0.62);
          canvas.save();
          canvas.translate(px, py);
          canvas.rotate(p.angle);
          canvas.drawOval(
            Rect.fromCenter(
              center: Offset.zero,
              width: p.size * 1.45,
              height: p.size * 0.85,
            ),
            paint,
          );
          canvas.restore();
          break;

        case BoardParticleStyle.bamboo:
          final colors = const [
            Color(0xFF6BA876),
            Color(0xFF83B88C),
            Color(0xFF569062),
          ];
          paint.color = colors[p.tintIndex].withValues(alpha: 0.44);
          canvas.save();
          canvas.translate(px, py);
          canvas.rotate(p.angle);
          canvas.drawOval(
            Rect.fromCenter(
              center: Offset.zero,
              width: p.size * 2.1,
              height: p.size * 0.55,
            ),
            paint,
          );
          canvas.restore();
          break;

        case BoardParticleStyle.autumnLeaves:
          final colors = const [
            Color(0xFFD9532F),
            Color(0xFFE68A2E),
            Color(0xFFC43B2B),
          ];
          paint.color = colors[p.tintIndex].withValues(alpha: 0.54);
          canvas.save();
          canvas.translate(px, py);
          canvas.rotate(p.angle);
          final path = Path()
            ..moveTo(0, -p.size)
            ..quadraticBezierTo(p.size * 0.9, -p.size * 0.2, 0, p.size)
            ..quadraticBezierTo(-p.size * 0.9, -p.size * 0.2, 0, -p.size)
            ..close();
          canvas.drawPath(path, paint);
          canvas.restore();
          break;

        case BoardParticleStyle.stars:
          final twinkle = 0.28 + 0.52 * (0.5 + 0.5 * sin(elapsed * 2.2 + p.phase));
          final colors = const [
            Color(0xFFFFF3C4),
            Color(0xFFDCEEFF),
            Color(0xFFFFE599),
          ];
          paint.color = colors[p.tintIndex].withValues(alpha: twinkle);
          canvas.drawCircle(Offset(px, py), p.size, paint);
          if (p.size > 2.8) {
            paint.color = Colors.white.withValues(alpha: twinkle * 0.65);
            canvas.drawRect(
              Rect.fromCenter(
                center: Offset(px, py),
                width: p.size * 3.0,
                height: 0.9,
              ),
              paint,
            );
            canvas.drawRect(
              Rect.fromCenter(
                center: Offset(px, py),
                width: 0.9,
                height: p.size * 3.0,
              ),
              paint,
            );
          }
          break;

        case BoardParticleStyle.aurora:
          final shimmer = 0.24 + 0.50 * (0.5 + 0.5 * sin(elapsed * 1.8 + p.phase));
          final colors = const [
            Color(0xFF9DF7DE),
            Color(0xFFD8B4FE),
            Color(0xFFE0F7FA),
          ];
          paint.color = colors[p.tintIndex].withValues(alpha: shimmer);
          canvas.drawCircle(Offset(px, py), p.size * 1.15, paint);
          break;

        case BoardParticleStyle.none:
          break;
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}

class _BoardParticle {
  double x;
  double y;
  double speedY;
  double driftX;
  double size;
  double phase;
  double spinSpeed;
  double angle = 0.0;
  int tintIndex;

  _BoardParticle({
    required this.x,
    required this.y,
    required this.speedY,
    required this.driftX,
    required this.size,
    required this.phase,
    required this.spinSpeed,
    required this.tintIndex,
  });
}
