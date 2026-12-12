import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import '../domain/shop.dart';
import '../domain/sound_service.dart';

/// Opens a large, crisp splash-art preview modal for any avatar (Shop or Gacha,
/// locked or unlocked) so players can inspect the full-body illustration, stack
/// poses, victory medal art, rarity/series info, and optionally buy or equip it.
Future<void> showAnimalSplashPreviewDialog(
  BuildContext context, {
  required String animalId,
  VoidCallback? onChanged,
  void Function(String seriesId)? onGoToGachaSeries,
  bool allowActions = true,
}) {
  SoundService.instance.play("tap");
  return showDialog<void>(
    context: context,
    barrierDismissible: true,
    builder: (ctx) => _AnimalSplashPreviewDialog(
      animalId: animalId,
      onChanged: onChanged,
      onGoToGachaSeries: onGoToGachaSeries,
      allowActions: allowActions,
    ),
  );
}

enum _PreviewPose {
  single,
  stack2,
  stack3,
  stack4,
  goal;

  String get label {
    switch (this) {
      case _PreviewPose.single:
        return "1×";
      case _PreviewPose.stack2:
        return "2×";
      case _PreviewPose.stack3:
        return "3×";
      case _PreviewPose.stack4:
        return "4×";
      case _PreviewPose.goal:
        return "Goal";
    }
  }

  int? get stackValue {
    switch (this) {
      case _PreviewPose.single:
        return 1;
      case _PreviewPose.stack2:
        return 2;
      case _PreviewPose.stack3:
        return 3;
      case _PreviewPose.stack4:
        return 4;
      case _PreviewPose.goal:
        return null;
    }
  }
}

class _AnimalSplashPreviewDialog extends StatefulWidget {
  final String animalId;
  final VoidCallback? onChanged;
  final void Function(String seriesId)? onGoToGachaSeries;
  final bool allowActions;

  const _AnimalSplashPreviewDialog({
    required this.animalId,
    this.onChanged,
    this.onGoToGachaSeries,
    this.allowActions = true,
  });

  @override
  State<_AnimalSplashPreviewDialog> createState() =>
      _AnimalSplashPreviewDialogState();
}

class _AnimalSplashPreviewDialogState
    extends State<_AnimalSplashPreviewDialog> {
  _PreviewPose _pose = _PreviewPose.single;
  int _hopFrameIndex = 0;
  Timer? _hopTimer;
  bool _isHopping = false;
  bool _precached = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_precached) {
      _precached = true;
      _precacheAnimalFrames();
    }
  }

  @override
  void didUpdateWidget(covariant _AnimalSplashPreviewDialog oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.animalId != widget.animalId) {
      _precacheAnimalFrames();
    }
  }

  void _precacheAnimalFrames() {
    final shop = Shop.instance;
    final orderedPaths = <String>{
      // Prioritize 1x idle + hop frames first so the initial tap is instant
      ...shop.getJumpFrames(widget.animalId, 1),
      // Next prioritize the resting pose for each tab (2x, 3x, 4x, Goal)
      shop.getImagePath(widget.animalId, 2),
      shop.getImagePath(widget.animalId, 3),
      shop.getImagePath(widget.animalId, 4),
      shop.getGoalImagePath(widget.animalId),
      // Finally warm up remaining hop frames for stacked poses
      ...shop.getJumpFrames(widget.animalId, 2),
      ...shop.getJumpFrames(widget.animalId, 3),
      ...shop.getJumpFrames(widget.animalId, 4),
    };
    for (final path in orderedPaths) {
      precacheImage(AssetImage(path), context).catchError((_) {});
    }
  }

  @override
  void dispose() {
    _hopTimer?.cancel();
    super.dispose();
  }

  void _triggerHop() {
    if (_isHopping) return;
    SoundService.instance.play("tap");
    _hopTimer?.cancel();
    setState(() {
      _isHopping = true;
      _hopFrameIndex = 1;
    });
    int step = 1;
    _hopTimer = Timer.periodic(const Duration(milliseconds: 95), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      step++;
      if (step >= 4) {
        t.cancel();
        setState(() {
          _hopFrameIndex = 0;
          _isHopping = false;
        });
      } else {
        setState(() => _hopFrameIndex = step);
      }
    });
  }

  String _currentAssetPath(Shop shop) {
    final stack = _pose.stackValue;
    if (stack == null) {
      return shop.getGoalImagePath(widget.animalId);
    }
    if (_isHopping) {
      final frames = shop.getJumpFrames(widget.animalId, stack);
      return frames[_hopFrameIndex.clamp(0, frames.length - 1)];
    }
    return shop.getImagePath(widget.animalId, stack);
  }

  Future<void> _equip(int playerIndex) async {
    final shop = Shop.instance;
    final selected = shop.getSelectedAnimals();
    if (playerIndex == 0) {
      if (selected[1] == widget.animalId) {
        shop.switchAvatars();
      } else {
        shop.changeAvatar(0, widget.animalId);
      }
    } else {
      if (selected[0] == widget.animalId) {
        shop.switchAvatars();
      } else {
        shop.changeAvatar(1, widget.animalId);
      }
    }
    await shop.saveAvatars();
    SoundService.instance.play("tap");
    widget.onChanged?.call();
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final shop = Shop.instance;
    final mq = MediaQuery.of(context).size;
    final gachaInfo = shop.getGachaAnimalInfo(widget.animalId);
    final series =
        gachaInfo != null ? Shop.getGachaSeriesById(gachaInfo.seriesId) : null;
    final shopCost = shop.costs[widget.animalId];
    final isOwned = shop.isUnlocked(widget.animalId);
    final selected = shop.getSelectedAnimals();
    final isP1 = selected[0] == widget.animalId;
    final isP2 = selected[1] == widget.animalId;
    final coins = shop.getCoins();

    final Color accentColor = gachaInfo != null
        ? Color(gachaInfo.rarity.colorValue)
        : (shopCost == 0 ? const Color(0xFF38BDF8) : const Color(0xFF56AFC1));
    final Color seriesAccent =
        series != null ? Color(series.accentColorValue) : accentColor;

    final double dialogMaxWidth = min(mq.width - 28, 390.0);
    final double stageHeight = min(240.0, max(140.0, mq.height * 0.33));
    final double artSize = stageHeight - 24.0;
    final bool isGoalHop = _pose == _PreviewPose.goal && _isHopping;

    final nowUtc = DateTime.now().toUtc();
    final bool seriesActive = series != null && series.isActiveAt(nowUtc);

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
                color: accentColor.withValues(alpha: 0.78),
                width: 2.0,
              ),
              boxShadow: [
                BoxShadow(
                  color: accentColor.withValues(alpha: 0.28),
                  blurRadius: 26,
                  spreadRadius: 2,
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Pinned top bar: Rarity/Source badges + always-reachable Close button
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 5,
                        children: [
                          if (gachaInfo != null)
                            _badge(
                              label: gachaInfo.rarity.label,
                              color: accentColor,
                              filled: true,
                            )
                          else
                            _badge(
                              label: shopCost == 0
                                  ? "FREE STARTER"
                                  : "SHOP AVATAR",
                              color: accentColor,
                              filled: true,
                            ),
                          if (series != null)
                            _badge(
                              label: series.badgeLabel != null
                                  ? "LIMITED ${series.badgeLabel!}"
                                  : series.shortName.toUpperCase(),
                              color: seriesAccent,
                              filled: false,
                            ),
                          _badge(
                            label: isOwned ? "OWNED" : "LOCKED",
                            color: isOwned
                                ? Colors.greenAccent
                                : Colors.white60,
                            filled: false,
                            icon: isOwned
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
                  // Large Splash Art Stage (tap to hop!)
                  GestureDetector(
                    onTap: _triggerHop,
                    child: MouseRegion(
                      cursor: SystemMouseCursors.click,
                      child: Container(
                        width: double.infinity,
                        height: stageHeight,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(18),
                          gradient: RadialGradient(
                            center: Alignment.center,
                            radius: 0.78,
                            colors: [
                              accentColor.withValues(alpha: 0.28),
                              accentColor.withValues(alpha: 0.08),
                              const Color(0xFF131E29),
                            ],
                          ),
                          border: Border.all(
                            color: accentColor.withValues(alpha: 0.35),
                            width: 1.2,
                          ),
                        ),
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            // Subtle glowing pedestal ring
                            Container(
                              width: artSize * 0.88,
                              height: artSize * 0.88,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: Colors.white.withValues(alpha: 0.05),
                                border: Border.all(
                                  color: accentColor.withValues(alpha: 0.22),
                                  width: 1.2,
                                ),
                              ),
                            ),
                            // Full-size crisp animal splash art
                            AnimatedContainer(
                              duration: const Duration(milliseconds: 110),
                              transform: Matrix4.translationValues(
                                0,
                                isGoalHop ? -14.0 : 0.0,
                                0,
                              ),
                              child: Image.asset(
                                _currentAssetPath(shop),
                                width: artSize,
                                height: artSize,
                                fit: BoxFit.contain,
                                gaplessPlayback: true,
                                filterQuality: FilterQuality.medium,
                                errorBuilder: (_, _, _) => Icon(
                                  Icons.pets,
                                  color: accentColor,
                                  size: artSize * 0.5,
                                ),
                              ),
                            ),
                            Positioned(
                              right: 10,
                              bottom: 8,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.42),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: const Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.touch_app,
                                      color: Colors.white60,
                                      size: 11,
                                    ),
                                    SizedBox(width: 3),
                                    Text(
                                      "Tap to hop",
                                      style: TextStyle(
                                        color: Colors.white60,
                                        fontSize: 9.5,
                                        fontWeight: FontWeight.w600,
                                      ),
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
                  const SizedBox(height: 10),

                  // Pose / Stack Preview Selector (1×, 2×, 3×, 4×, Goal)
                  Container(
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      color: const Color(0xFF131E29),
                      borderRadius: BorderRadius.circular(11),
                      border: Border.all(color: Colors.white10),
                    ),
                    child: Row(
                      children: _PreviewPose.values.map((p) {
                        final active = _pose == p;
                        return Expanded(
                          child: InkWell(
                            borderRadius: BorderRadius.circular(8),
                            onTap: () {
                              if (_pose != p) {
                                SoundService.instance.play("tap");
                                _hopTimer?.cancel();
                                setState(() {
                                  _pose = p;
                                  _isHopping = false;
                                  _hopFrameIndex = 0;
                                });
                              }
                            },
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 140),
                              padding: const EdgeInsets.symmetric(
                                vertical: 6,
                                horizontal: 2,
                              ),
                              decoration: BoxDecoration(
                                color: active
                                    ? accentColor.withValues(alpha: 0.28)
                                    : Colors.transparent,
                                borderRadius: BorderRadius.circular(8),
                                border: active
                                    ? Border.all(
                                        color:
                                            accentColor.withValues(alpha: 0.8),
                                      )
                                    : null,
                              ),
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  p.label,
                                  style: TextStyle(
                                    color: active
                                        ? Colors.white
                                        : Colors.white60,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 11.5,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Animal Display Name & Flavor Tagline
                  Text(
                    shop.getAnimalDisplayName(widget.animalId),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 21,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.2,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    shop.getAnimalTagline(widget.animalId),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 12.5,
                      height: 1.32,
                    ),
                  ),

                  if (widget.allowActions) ...[
                    const SizedBox(height: 14),
                    _buildActionFooter(
                      context: context,
                      shop: shop,
                      isOwned: isOwned,
                      isP1: isP1,
                      isP2: isP2,
                      shopCost: shopCost,
                      coins: coins,
                      series: series,
                      seriesActive: seriesActive,
                      seriesAccent: seriesAccent,
                    ),
                  ],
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

  Widget _buildActionFooter({
    required BuildContext context,
    required Shop shop,
    required bool isOwned,
    required bool isP1,
    required bool isP2,
    required int? shopCost,
    required int coins,
    required GachaSeries? series,
    required bool seriesActive,
    required Color seriesAccent,
  }) {
    if (isOwned) {
      return Row(
        children: [
          Expanded(
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: isP1
                    ? const Color(0xFF0E7490)
                    : const Color(0xFF56AFC1),
                foregroundColor: Colors.white,
                padding:
                    const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(11),
                  side: isP1
                      ? const BorderSide(color: Colors.cyanAccent, width: 1.4)
                      : BorderSide.none,
                ),
              ),
              icon: Icon(
                isP1 ? Icons.check_circle : Icons.person,
                size: 16,
              ),
              label: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  isP1 ? "P1 ACTIVE" : "EQUIP P1",
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 12.5,
                  ),
                ),
              ),
              onPressed: () => _equip(0),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: isP2
                    ? const Color(0xFFB45309)
                    : const Color(0xFFD97706),
                foregroundColor: Colors.white,
                padding:
                    const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(11),
                  side: isP2
                      ? const BorderSide(color: Colors.amberAccent, width: 1.4)
                      : BorderSide.none,
                ),
              ),
              icon: Icon(
                isP2 ? Icons.check_circle : Icons.person_outline,
                size: 16,
              ),
              label: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  isP2 ? "P2 ACTIVE" : "EQUIP P2",
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 12.5,
                  ),
                ),
              ),
              onPressed: () => _equip(1),
            ),
          ),
        ],
      );
    }

    if (shopCost != null) {
      final canAfford = coins >= shopCost;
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
                padding:
                    const EdgeInsets.symmetric(vertical: 11, horizontal: 12),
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
                "UNLOCK FOR $shopCost COINS",
                style: const TextStyle(
                  fontWeight: FontWeight.w900,
                  fontSize: 13,
                ),
              ),
              onPressed: canAfford
                  ? () {
                      if (shop.makePurchase(widget.animalId)) {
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
                "Need ${shopCost - coins} more coins to unlock",
                style: const TextStyle(
                  color: Colors.white54,
                  fontSize: 11,
                ),
              ),
            ),
        ],
      );
    }

    if (series != null) {
      if (seriesActive && widget.onGoToGachaSeries != null) {
        return SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: seriesAccent,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(11),
              ),
            ),
            icon: const Icon(Icons.auto_awesome, size: 17),
            label: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                "TRY IN ${series.name.toUpperCase()}",
                style: const TextStyle(
                  fontWeight: FontWeight.w900,
                  fontSize: 12.5,
                ),
              ),
            ),
            onPressed: () {
              Navigator.pop(context);
              widget.onGoToGachaSeries!(series.id);
            },
          ),
        );
      }

      final String sourceText = seriesActive
          ? "Available in ${series.name} (Shop → Gacha)"
          : series.recurringMonthName != null
              ? "Seasonal ${series.name} • Returns every ${series.recurringMonthName!}"
              : "Limited-Time ${series.name} Exclusive";
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
          color: seriesAccent.withValues(alpha: 0.16),
          borderRadius: BorderRadius.circular(11),
          border: Border.all(color: seriesAccent.withValues(alpha: 0.5)),
        ),
        child: Text(
          sourceText,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
          ),
        ),
      );
    }

    return const SizedBox.shrink();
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
