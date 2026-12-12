import 'dart:math';
import 'package:flutter/material.dart';
import '../domain/shop.dart';
import '../domain/sound_service.dart';
import 'ambient_board_particles.dart';

/// Opens a large interactive preview modal for any Yut board background so
/// players can inspect both the playable board layout (with theme-tinted grid,
/// tiles, live ambient particles, and their equipped avatars) and the clean
/// artwork before unlocking or equipping it.
Future<void> showBoardPreviewDialog(
  BuildContext context, {
  required BoardBackground background,
  VoidCallback? onChanged,
}) {
  SoundService.instance.play("tap");
  return showDialog<void>(
    context: context,
    barrierDismissible: true,
    builder: (ctx) => _BoardPreviewDialog(
      background: background,
      onChanged: onChanged,
    ),
  );
}

class _BoardPreviewDialog extends StatefulWidget {
  final BoardBackground background;
  final VoidCallback? onChanged;

  const _BoardPreviewDialog({
    required this.background,
    this.onChanged,
  });

  @override
  State<_BoardPreviewDialog> createState() => _BoardPreviewDialogState();
}

class _BoardPreviewDialogState extends State<_BoardPreviewDialog> {
  bool _showBoardOverlay = true;
  bool _precached = false;

  // Normalized (0..1) Yut board node positions: 5 special nodes + 24 normal nodes
  static const List<Offset> _specialNodes = [
    Offset(1.0, 1.0), // 0: Start (bottom-right)
    Offset(1.0, 0.0), // 5: Top-right
    Offset(0.0, 0.0), // 10: Top-left
    Offset(0.0, 1.0), // 15: Bottom-left
    Offset(0.5, 0.5), // 22: Center
  ];

  static const List<Offset> _regularNodes = [
    // Right edge (bottom -> top)
    Offset(1.0, 0.8),
    Offset(1.0, 0.6),
    Offset(1.0, 0.4),
    Offset(1.0, 0.2),
    // Top edge (right -> left)
    Offset(0.8, 0.0),
    Offset(0.6, 0.0),
    Offset(0.4, 0.0),
    Offset(0.2, 0.0),
    // Left edge (top -> bottom)
    Offset(0.0, 0.2),
    Offset(0.0, 0.4),
    Offset(0.0, 0.6),
    Offset(0.0, 0.8),
    // Bottom edge (left -> right)
    Offset(0.2, 1.0),
    Offset(0.4, 1.0),
    Offset(0.6, 1.0),
    Offset(0.8, 1.0),
    // Diagonals
    Offset(5 / 6, 1 / 6),
    Offset(4 / 6, 2 / 6),
    Offset(2 / 6, 4 / 6),
    Offset(1 / 6, 5 / 6),
    Offset(1 / 6, 1 / 6),
    Offset(2 / 6, 2 / 6),
    Offset(4 / 6, 4 / 6),
    Offset(5 / 6, 5 / 6),
  ];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_precached) {
      _precached = true;
      final shop = Shop.instance;
      final selected = shop.getSelectedAnimals();
      final paths = <String>{
        widget.background.assetPath,
        "assets/images/board_lines.png",
        "assets/images/orange_marker.png",
        "assets/images/blue_marker.png",
        "assets/images/start_tile.png",
        shop.getImagePath(selected[0], 1),
        shop.getImagePath(selected[1], 1),
      };
      for (final p in paths) {
        precacheImage(AssetImage(p), context).catchError((_) {});
      }
    }
  }

  String _particleLabel(BoardParticleStyle style) {
    switch (style) {
      case BoardParticleStyle.bamboo:
        return "BAMBOO LEAVES";
      case BoardParticleStyle.petals:
        return "SAKURA PETALS";
      case BoardParticleStyle.autumnLeaves:
        return "MAPLE LEAVES";
      case BoardParticleStyle.stars:
        return "TWINKLING STARS";
      case BoardParticleStyle.aurora:
        return "AURORA GLOW";
      case BoardParticleStyle.none:
        return "";
    }
  }

  @override
  Widget build(BuildContext context) {
    final shop = Shop.instance;
    final bg = widget.background;
    final mq = MediaQuery.of(context).size;
    final isOwned = shop.isBackgroundUnlocked(bg.id);
    final isEquipped = shop.getSelectedBackgroundId() == bg.id;
    final coins = shop.getCoins();
    final selectedAnimals = shop.getSelectedAnimals();
    final accent = Color(bg.previewAccentValue);

    final double dialogMaxWidth = min(mq.width - 28, 410.0);
    final double stageSize = min(
      dialogMaxWidth - 32.0,
      min(290.0, max(150.0, mq.height * 0.39)),
    );

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 18),
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0.86, end: 1.0),
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutBack,
        builder: (context, scale, child) =>
            Transform.scale(scale: scale, child: child),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: dialogMaxWidth,
            maxHeight: mq.height - 36,
          ),
          child: Container(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0xFF243647), Color(0xFF192633)],
              ),
              borderRadius: BorderRadius.circular(22),
              border: Border.all(
                color: accent.withValues(alpha: 0.78),
                width: 2.0,
              ),
              boxShadow: [
                BoxShadow(
                  color: accent.withValues(alpha: 0.28),
                  blurRadius: 26,
                  spreadRadius: 2,
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Pinned header: badges + always-reachable close button
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 5,
                        children: [
                          _badge(
                            label: bg.cost == 0
                                ? "DEFAULT BOARD"
                                : "BOARD THEME",
                            color: accent,
                            filled: true,
                          ),
                          if (bg.particleStyle != BoardParticleStyle.none)
                            _badge(
                              label: _particleLabel(bg.particleStyle),
                              color: Colors.amberAccent,
                              filled: false,
                              icon: Icons.auto_awesome,
                            ),
                          _badge(
                            label: isEquipped
                                ? "EQUIPPED"
                                : isOwned
                                    ? "OWNED"
                                    : "LOCKED",
                            color: isEquipped
                                ? const Color(0xFF7DD3FC)
                                : isOwned
                                    ? Colors.greenAccent
                                    : Colors.white60,
                            filled: false,
                            icon: isEquipped || isOwned
                                ? Icons.check_circle
                                : Icons.lock_outline,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 6),
                    Material(
                      color: Colors.white10,
                      shape: const CircleBorder(),
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: () => Navigator.pop(context),
                        child: const Padding(
                          padding: EdgeInsets.all(6),
                          child: Icon(
                            Icons.close,
                            color: Colors.white70,
                            size: 18,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),

                Flexible(
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // Large Square Board Preview Stage
                        Center(
                          child: Container(
                            width: stageSize,
                            height: stageSize,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: accent.withValues(alpha: 0.55),
                                width: 1.6,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.35),
                                  blurRadius: 14,
                                  offset: const Offset(0, 6),
                                ),
                              ],
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(14.5),
                              child: Stack(
                                fit: StackFit.expand,
                                children: [
                                  Image.asset(
                                    bg.assetPath,
                                    fit: BoxFit.cover,
                                    gaplessPlayback: true,
                                    errorBuilder: (_, _, _) =>
                                        Container(color: accent),
                                  ),
                                  if (bg.particleStyle !=
                                      BoardParticleStyle.none)
                                    AmbientBoardParticles(
                                      style: bg.particleStyle,
                                    ),
                                  AnimatedOpacity(
                                    opacity: _showBoardOverlay ? 1.0 : 0.0,
                                    duration: const Duration(milliseconds: 180),
                                    child: IgnorePointer(
                                      child: _buildMiniBoardOverlay(
                                        stageSize: stageSize,
                                        bg: bg,
                                        p1Asset: shop.getImagePath(
                                            selectedAnimals[0], 1),
                                        p2Asset: shop.getImagePath(
                                            selectedAnimals[1], 1),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),

                        // Toggle between Playable Board View & Clean Artwork
                        Container(
                          padding: const EdgeInsets.all(3),
                          decoration: BoxDecoration(
                            color: const Color(0xFF131E29),
                            borderRadius: BorderRadius.circular(11),
                            border: Border.all(color: Colors.white10),
                          ),
                          child: Row(
                            children: [
                              _viewTogglePill(
                                label: "Board View",
                                icon: Icons.grid_on,
                                active: _showBoardOverlay,
                                accent: accent,
                                onTap: () {
                                  if (!_showBoardOverlay) {
                                    SoundService.instance.play("tap");
                                    setState(() => _showBoardOverlay = true);
                                  }
                                },
                              ),
                              _viewTogglePill(
                                label: "Clean Art",
                                icon: Icons.wallpaper,
                                active: !_showBoardOverlay,
                                accent: accent,
                                onTap: () {
                                  if (_showBoardOverlay) {
                                    SoundService.instance.play("tap");
                                    setState(() => _showBoardOverlay = false);
                                  }
                                },
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),

                        // Board Name & Subtitle
                        Text(
                          bg.name,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 20,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.2,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          bg.subtitle,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 12.5,
                            height: 1.3,
                          ),
                        ),
                        const SizedBox(height: 14),

                        // Contextual Action Footer
                        _buildActionFooter(
                          shop: shop,
                          bg: bg,
                          isOwned: isOwned,
                          isEquipped: isEquipped,
                          coins: coins,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMiniBoardOverlay({
    required double stageSize,
    required BoardBackground bg,
    required String p1Asset,
    required String p2Asset,
  }) {
    final double pad = stageSize * 0.13;
    final double gridSpan = stageSize - pad * 2;
    final double nodeSize = stageSize * 0.088;
    final double pieceSize = stageSize * 0.155;

    Offset toPos(Offset norm) =>
        Offset(pad + norm.dx * gridSpan, pad + norm.dy * gridSpan);

    final p1Pos = toPos(const Offset(1.0, 0.6)); // Tile 2 (right edge)
    final p2Pos = toPos(const Offset(0.5, 0.5)); // Center shortcut tile
    final startPos = toPos(const Offset(1.0, 1.0)); // Tile 0 (Start)

    return Stack(
      children: [
        // Theme-tinted board lines
        Positioned(
          left: pad,
          top: pad,
          width: gridSpan,
          height: gridSpan,
          child: Opacity(
            opacity: bg.lineOpacity,
            child: Image.asset(
              "assets/images/board_lines.png",
              color: Color(bg.lineColorValue),
              colorBlendMode: BlendMode.srcIn,
              fit: BoxFit.fill,
              gaplessPlayback: true,
            ),
          ),
        ),
        // Regular tile markers
        ..._regularNodes.map((n) {
          final c = toPos(n);
          return Positioned(
            left: c.dx - nodeSize * 0.44,
            top: c.dy - nodeSize * 0.44,
            width: nodeSize * 0.88,
            height: nodeSize * 0.88,
            child: Image.asset(
              "assets/images/blue_marker.png",
              gaplessPlayback: true,
            ),
          );
        }),
        // Special corner & center markers
        ..._specialNodes.map((n) {
          final c = toPos(n);
          return Positioned(
            left: c.dx - nodeSize * 0.54,
            top: c.dy - nodeSize * 0.54,
            width: nodeSize * 1.08,
            height: nodeSize * 1.08,
            child: Image.asset(
              "assets/images/orange_marker.png",
              gaplessPlayback: true,
            ),
          );
        }),
        // Start banner at bottom-right
        Positioned(
          left: startPos.dx - nodeSize * 0.42,
          top: startPos.dy - nodeSize * 0.42,
          width: nodeSize * 0.84,
          height: nodeSize * 0.84,
          child: Image.asset(
            "assets/images/start_tile.png",
            gaplessPlayback: true,
          ),
        ),
        // Player's own equipped P1 & P2 sample pieces on the board
        Positioned(
          left: p2Pos.dx - pieceSize / 2,
          top: p2Pos.dy - pieceSize * 0.62,
          width: pieceSize,
          height: pieceSize,
          child: Image.asset(
            p2Asset,
            fit: BoxFit.contain,
            gaplessPlayback: true,
          ),
        ),
        Positioned(
          left: p1Pos.dx - pieceSize / 2,
          top: p1Pos.dy - pieceSize * 0.62,
          width: pieceSize,
          height: pieceSize,
          child: Image.asset(
            p1Asset,
            fit: BoxFit.contain,
            gaplessPlayback: true,
          ),
        ),
      ],
    );
  }

  Widget _viewTogglePill({
    required String label,
    required IconData icon,
    required bool active,
    required Color accent,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 6),
          decoration: BoxDecoration(
            color: active ? accent.withValues(alpha: 0.28) : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
            border: active
                ? Border.all(color: accent.withValues(alpha: 0.8))
                : null,
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  icon,
                  size: 13,
                  color: active ? Colors.white : Colors.white60,
                ),
                const SizedBox(width: 5),
                Text(
                  label,
                  style: TextStyle(
                    color: active ? Colors.white : Colors.white60,
                    fontWeight: FontWeight.w800,
                    fontSize: 11.5,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildActionFooter({
    required Shop shop,
    required BoardBackground bg,
    required bool isOwned,
    required bool isEquipped,
    required int coins,
  }) {
    if (isEquipped) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
        decoration: BoxDecoration(
          color: const Color(0xFF56AFC1).withValues(alpha: 0.22),
          borderRadius: BorderRadius.circular(11),
          border: Border.all(color: const Color(0xFF56AFC1)),
        ),
        child: const Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.check_circle, color: Colors.cyanAccent, size: 17),
            SizedBox(width: 6),
            Flexible(
              child: Text(
                "EQUIPPED ON GAME BOARD",
                style: TextStyle(
                  color: Colors.cyanAccent,
                  fontWeight: FontWeight.w900,
                  fontSize: 12.5,
                ),
              ),
            ),
          ],
        ),
      );
    }

    if (isOwned) {
      return SizedBox(
        width: double.infinity,
        child: ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFF56AFC1),
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 12),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(11),
            ),
          ),
          icon: const Icon(Icons.wallpaper, size: 17),
          label: const Text(
            "USE THIS BOARD",
            style: TextStyle(
              fontWeight: FontWeight.w900,
              fontSize: 13,
            ),
          ),
          onPressed: () {
            shop.selectBackground(bg.id);
            SoundService.instance.play("tap");
            widget.onChanged?.call();
            if (mounted) setState(() {});
          },
        ),
      );
    }

    final canAfford = coins >= bg.cost;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF27AE60),
              foregroundColor: Colors.white,
              disabledBackgroundColor: Colors.white12,
              padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(11),
              ),
            ),
            icon: const Icon(
              Icons.monetization_on,
              color: Color(0xFFFDE68A),
              size: 18,
            ),
            label: Text(
              "UNLOCK FOR ${bg.cost} COINS",
              style: const TextStyle(
                fontWeight: FontWeight.w900,
                fontSize: 13,
              ),
            ),
            onPressed: canAfford
                ? () {
                    if (shop.purchaseBackground(bg.id)) {
                      SoundService.instance.play("bonus", haptic: true);
                      widget.onChanged?.call();
                      if (mounted) setState(() {});
                    }
                  }
                : null,
          ),
        ),
        if (!canAfford)
          Padding(
            padding: const EdgeInsets.only(top: 5),
            child: Text(
              "Need ${bg.cost - coins} more coins to unlock",
              style: const TextStyle(
                color: Colors.white54,
                fontSize: 11,
              ),
            ),
          ),
      ],
    );
  }

  Widget _badge({
    required String label,
    required Color color,
    required bool filled,
    IconData? icon,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: filled ? 0.24 : 0.14),
        borderRadius: BorderRadius.circular(9),
        border: Border.all(
          color: color.withValues(alpha: filled ? 0.8 : 0.55),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, color: color, size: 11),
            const SizedBox(width: 3),
          ],
          Text(
            label,
            style: TextStyle(
              color: filled ? color : Colors.white,
              fontSize: 9.5,
              fontWeight: FontWeight.w900,
              letterSpacing: 0.5,
            ),
          ),
        ],
      ),
    );
  }
}
