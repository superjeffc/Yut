import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import '../domain/shop.dart';
import '../domain/sound_service.dart';
import 'animal_preview_dialog.dart';
import 'board_preview_dialog.dart';

Future<void> showShopHubDialog(
  BuildContext context, {
  int initialTab = 0,
  String? initialSeriesId,
  VoidCallback? onChanged,
}) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => _ShopHubDialog(
      initialTab: initialTab,
      initialSeriesId: initialSeriesId,
      onChanged: onChanged,
    ),
  );
}

class _ShopHubDialog extends StatefulWidget {
  final int initialTab;
  final String? initialSeriesId;
  final VoidCallback? onChanged;

  const _ShopHubDialog({
    this.initialTab = 0,
    this.initialSeriesId,
    this.onChanged,
  });

  @override
  State<_ShopHubDialog> createState() => _ShopHubDialogState();
}

class _ShopHubDialogState extends State<_ShopHubDialog>
    with SingleTickerProviderStateMixin {
  late int _tabIndex;
  late String _selectedSeriesId;
  late final AnimationController _shakeController;
  bool _isPulling = false;
  Timer? _pullTimer;

  @override
  void initState() {
    super.initState();
    _tabIndex = widget.initialTab.clamp(0, 2);

    final activeSeries = Shop.instance.getActiveGachaSeries();
    if (widget.initialSeriesId != null &&
        activeSeries.any((s) => s.id == widget.initialSeriesId)) {
      _selectedSeriesId = widget.initialSeriesId!;
    } else if (activeSeries.isNotEmpty) {
      // Default to first active series (or permanent Critters if present)
      _selectedSeriesId = activeSeries.first.id;
    } else {
      _selectedSeriesId = Shop.defaultGachaSeriesId;
    }

    _shakeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 520),
    );
  }

  @override
  void dispose() {
    _pullTimer?.cancel();
    _shakeController.dispose();
    super.dispose();
  }

  void _notifyChanged() {
    if (mounted) setState(() {});
    widget.onChanged?.call();
  }

  IconData _seriesIcon(GachaSeries series) {
    switch (series.iconStyle) {
      case GachaSeriesIcon.snowflake:
        return Icons.ac_unit;
      case GachaSeriesIcon.celebration:
        return Icons.celebration;
      case GachaSeriesIcon.sparkle:
        return Icons.auto_awesome;
    }
  }

  void _openAnimalPreview(String animalId) {
    showAnimalSplashPreviewDialog(
      context,
      animalId: animalId,
      onChanged: _notifyChanged,
      onGoToGachaSeries: (seriesId) {
        if (!mounted) return;
        setState(() {
          _selectedSeriesId = seriesId;
          _tabIndex = 2;
        });
      },
    );
  }

  Future<void> _equipAnimal(int playerIndex, String animal) async {
    final shop = Shop.instance;
    final selected = shop.getSelectedAnimals();
    if (playerIndex == 0) {
      if (selected[1] == animal) {
        shop.switchAvatars();
      } else {
        shop.changeAvatar(0, animal);
      }
    } else {
      if (selected[0] == animal) {
        shop.switchAvatars();
      } else {
        shop.changeAvatar(1, animal);
      }
    }
    await shop.saveAvatars();
    SoundService.instance.play("tap");
    _notifyChanged();
  }

  void _triggerGachaPull(GachaSeries series) {
    final shop = Shop.instance;
    if (_isPulling ||
        !shop.isGachaSeriesActive(series.id) ||
        shop.isGachaComplete(seriesId: series.id) ||
        shop.getCoins() < series.pullCost) {
      return;
    }

    setState(() => _isPulling = true);
    SoundService.instance.play("throw", haptic: true);
    _shakeController.forward(from: 0.0);

    _pullTimer?.cancel();
    _pullTimer = Timer(const Duration(milliseconds: 520), () {
      if (!mounted) return;
      final result = shop.pullGacha(seriesId: series.id);
      setState(() => _isPulling = false);
      widget.onChanged?.call();
      if (result == null) return;

      if (result.outcome == GachaPullOutcome.newAnimal) {
        SoundService.instance
            .play("gacha_new", haptic: true, heavyHaptic: true);
      } else {
        SoundService.instance.play("gacha_coin", haptic: true);
      }

      _showGachaRevealDialog(result, series);
    });
  }

  Future<void> _showGachaRevealDialog(
    GachaPullResult result,
    GachaSeries series,
  ) async {
    final shop = Shop.instance;
    await showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (ctx) {
        final isNew = result.outcome == GachaPullOutcome.newAnimal;
        final isDupe = result.outcome == GachaPullOutcome.duplicateAnimal;
        final animal = result.animal;
        final accentColor = animal != null
            ? Color(animal.rarity.colorValue)
            : const Color(0xFFF1C40F);

        return Dialog(
          backgroundColor: Colors.transparent,
          insetPadding:
              const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0.72, end: 1.0),
            duration: const Duration(milliseconds: 300),
            curve: Curves.elasticOut,
            builder: (context, scale, child) =>
                Transform.scale(scale: scale, child: child),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 340),
              child: Container(
                padding: const EdgeInsets.fromLTRB(18, 18, 18, 14),
                decoration: BoxDecoration(
                  color: const Color(0xFF1F2D3A),
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(
                    color: accentColor.withValues(alpha: 0.85),
                    width: 2.2,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: accentColor.withValues(alpha: 0.35),
                      blurRadius: 24,
                      spreadRadius: 2,
                    ),
                  ],
                ),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Top status badges
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        alignment: WrapAlignment.center,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: accentColor.withValues(alpha: 0.22),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: accentColor.withValues(alpha: 0.7),
                              ),
                            ),
                            child: Text(
                              isNew
                                  ? "NEW ${animal!.rarity.label} FRIEND!"
                                  : isDupe
                                      ? "DUPLICATE BONUS"
                                      : "LUCKY CAPSULE",
                              style: TextStyle(
                                color: accentColor,
                                fontSize: 11,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 0.8,
                              ),
                            ),
                          ),
                          if (isNew && series.badgeLabel != null)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: Color(series.accentColorValue)
                                    .withValues(alpha: 0.25),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: Color(series.accentColorValue),
                                ),
                              ),
                              child: Text(
                                "LIMITED ${series.badgeLabel!}",
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 10,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ),
                          if (result.triggeredHardPity)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.amber.withValues(alpha: 0.22),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: Colors.amberAccent),
                              ),
                              child: const Text(
                                "HARD PITY!",
                                style: TextStyle(
                                  color: Colors.amberAccent,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            )
                          else if (result.triggeredSoftPity)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color:
                                    Colors.deepOrange.withValues(alpha: 0.25),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: Colors.orangeAccent),
                              ),
                              child: const Text(
                                "SOFT PITY!",
                                style: TextStyle(
                                  color: Colors.orangeAccent,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 14),

                      // Showcase visual (tap to inspect full splash art & stacks)
                      GestureDetector(
                        onTap: animal != null
                            ? () => _openAnimalPreview(animal.id)
                            : null,
                        child: MouseRegion(
                          cursor: animal != null
                              ? SystemMouseCursors.click
                              : MouseCursor.defer,
                          child: Container(
                            width: 128,
                            height: 128,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: RadialGradient(
                                colors: [
                                  accentColor.withValues(alpha: 0.35),
                                  accentColor.withValues(alpha: 0.05),
                                ],
                              ),
                              border: Border.all(
                                color: accentColor.withValues(alpha: 0.45),
                                width: 1.5,
                              ),
                            ),
                            child: Center(
                              child: animal != null
                                  ? Image.asset(
                                      shop.getImagePath(animal.id, 1),
                                      width: 108,
                                      height: 108,
                                      fit: BoxFit.contain,
                                      gaplessPlayback: true,
                                      errorBuilder: (_, _, _) => Icon(
                                        Icons.pets,
                                        color: accentColor,
                                        size: 54,
                                      ),
                                    )
                                  : const Icon(
                                      Icons.monetization_on,
                                      color: Color(0xFFF1C40F),
                                      size: 68,
                                    ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),

                      Text(
                        isNew
                            ? animal!.displayName
                            : isDupe
                                ? "${animal!.displayName} (Owned)"
                                : (result.pouchLabel ?? "Lucky Coin Pouch"),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 20,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 6),

                      if (isNew)
                        Text(
                          animal!.tagline,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 12.5,
                            height: 1.3,
                          ),
                        )
                      else ...[
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF1C40F)
                                .withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: const Color(0xFFF1C40F)
                                  .withValues(alpha: 0.55),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.monetization_on,
                                color: Color(0xFFF1C40F),
                                size: 17,
                              ),
                              const SizedBox(width: 5),
                              Flexible(
                                child: Text(
                                  "+${result.coinsRefunded} coins refunded",
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Color(0xFFFDE68A),
                                    fontWeight: FontWeight.bold,
                                    fontSize: 13,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          result.pityAfter >= result.hardPityLimit - 1
                              ? "${series.shortName} pity ${result.pityAfter}/${result.hardPityLimit} — Next pull GUARANTEED NEW!"
                              : "${series.shortName} pity advanced to ${result.pityAfter}/${result.hardPityLimit}",
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: result.pityAfter >= result.hardPityLimit - 1
                                ? Colors.amberAccent
                                : Colors.white70,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                      const SizedBox(height: 16),

                      // Action Buttons
                      if (isNew) ...[
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF56AFC1),
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 11),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            icon: const Icon(Icons.check_circle, size: 18),
                            label: const Text(
                              "EQUIP AS P1",
                              style: TextStyle(fontWeight: FontWeight.bold),
                            ),
                            onPressed: () async {
                              await _equipAnimal(0, animal!.id);
                              if (ctx.mounted) Navigator.pop(ctx);
                            },
                          ),
                        ),
                        const SizedBox(height: 6),
                        TextButton(
                          onPressed: () => Navigator.pop(ctx),
                          child: const Text(
                            "AWESOME!",
                            style: TextStyle(
                              color: Colors.white70,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ] else
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF34495E),
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 11),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            onPressed: () => Navigator.pop(ctx),
                            child: const Text(
                              "NICE!",
                              style: TextStyle(fontWeight: FontWeight.bold),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final shop = Shop.instance;
    final coins = shop.getCoins();
    final mq = MediaQuery.of(context).size;
    final dialogWidth = min(mq.width - 28, 460.0);
    final contentHeight = min(475.0, max(250.0, mq.height * 0.64));
    final activeSeries = shop.getActiveGachaSeries();
    final canPullAnySeries = activeSeries.any(
      (s) => !shop.isGachaComplete(seriesId: s.id) && coins >= s.pullCost,
    );
    final hasHolidayEvent = shop.hasActiveLimitedGachaEvent();

    return AlertDialog(
      backgroundColor: const Color(0xFF2C3E50),
      insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      titlePadding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
      contentPadding: const EdgeInsets.fromLTRB(12, 4, 12, 6),
      actionsPadding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      title: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  "Shop & Gacha",
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 19,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: const Color(0xFFF1C40F),
                  borderRadius: BorderRadius.circular(15),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.monetization_on,
                        color: Colors.black, size: 17),
                    const SizedBox(width: 4),
                    Text(
                      "$coins",
                      style: const TextStyle(
                        color: Colors.black,
                        fontWeight: FontWeight.bold,
                        fontSize: 14.5,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          // 3-tab segmented switcher (compact & zero-overflow on 320px!)
          Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: const Color(0xFF1F2D3A),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                _buildTabPill(
                  index: 0,
                  icon: Icons.pets,
                  label: "Avatars",
                ),
                _buildTabPill(
                  index: 1,
                  icon: Icons.wallpaper,
                  label: "Boards",
                ),
                _buildTabPill(
                  index: 2,
                  icon: Icons.auto_awesome,
                  label: "Gacha",
                  showDot: canPullAnySeries || hasHolidayEvent,
                  dotColor: hasHolidayEvent
                      ? const Color(0xFFFB7185)
                      : const Color(0xFFF1C40F),
                ),
              ],
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: dialogWidth,
        height: contentHeight,
        child: IndexedStack(
          index: _tabIndex,
          children: [
            _buildAvatarsTab(shop, coins, activeSeries),
            _buildBoardsTab(shop, coins),
            _buildGachaTab(shop, coins, activeSeries),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text(
            "CLOSE",
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
          ),
        ),
      ],
    );
  }

  Widget _buildTabPill({
    required int index,
    required IconData icon,
    required String label,
    bool showDot = false,
    Color dotColor = const Color(0xFFF1C40F),
  }) {
    final selected = _tabIndex == index;
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(9),
        onTap: () {
          if (_tabIndex != index) {
            SoundService.instance.play("tap");
            setState(() => _tabIndex = index);
          }
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 4),
          decoration: BoxDecoration(
            color: selected ? const Color(0xFF56AFC1) : Colors.transparent,
            borderRadius: BorderRadius.circular(9),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  icon,
                  size: 15,
                  color: selected ? Colors.white : Colors.white70,
                ),
                const SizedBox(width: 4),
                Text(
                  label,
                  style: TextStyle(
                    color: selected ? Colors.white : Colors.white70,
                    fontWeight: FontWeight.bold,
                    fontSize: 12.5,
                  ),
                ),
                if (showDot && !selected) ...[
                  const SizedBox(width: 4),
                  Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: dotColor,
                      shape: BoxShape.circle,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ============================================================================
  // TAB 1: AVATARS (Unlocked Gacha Exclusives from ANY Series + 15 Shop Avatars)
  // ============================================================================
  Widget _buildAvatarsTab(
    Shop shop,
    int coins,
    List<GachaSeries> activeSeries,
  ) {
    final selected = shop.getSelectedAnimals();
    final unlockedGacha = shop.getUnlockedGachaAnimals();
    final incompleteActiveSeries = activeSeries
        .where((s) => !shop.isGachaComplete(seriesId: s.id))
        .toList();
    final limitedPromoSeries =
        incompleteActiveSeries.where((s) => s.isLimitedTime).firstOrNull;

    return ListView(
      padding: const EdgeInsets.only(top: 2, bottom: 6),
      children: [
        if (unlockedGacha.isNotEmpty) ...[
          const Padding(
            padding: EdgeInsets.fromLTRB(4, 2, 4, 4),
            child: Text(
              "GACHA EXCLUSIVES",
              style: TextStyle(
                color: Colors.amberAccent,
                fontSize: 11,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.0,
              ),
            ),
          ),
          ...unlockedGacha.map((g) {
            final series = Shop.getGachaSeriesById(g.seriesId);
            return _buildAvatarCard(
              shop: shop,
              animal: g.id,
              displayName: g.displayName,
              cost: null,
              isOwn: true,
              coins: coins,
              selected: selected,
              rarity: g.rarity,
              seriesBadge: series?.badgeLabel,
              seriesBadgeColor: series != null
                  ? Color(series.accentColorValue)
                  : null,
            );
          }),
          const Padding(
            padding: EdgeInsets.fromLTRB(4, 8, 4, 4),
            child: Text(
              "SHOP AVATARS",
              style: TextStyle(
                color: Colors.white60,
                fontSize: 11,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.0,
              ),
            ),
          ),
        ],
        ...shop.costs.keys.map((animal) {
          final isOwn = shop.isUnlocked(animal);
          final cost = shop.costs[animal]!;
          return _buildAvatarCard(
            shop: shop,
            animal: animal,
            displayName: animal,
            cost: cost,
            isOwn: isOwn,
            coins: coins,
            selected: selected,
          );
        }),
        if (incompleteActiveSeries.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () {
                SoundService.instance.play("tap");
                setState(() {
                  if (limitedPromoSeries != null) {
                    _selectedSeriesId = limitedPromoSeries.id;
                  }
                  _tabIndex = 2;
                });
              },
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: const Color(0xFF1F2D3A),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: (limitedPromoSeries != null
                            ? Color(limitedPromoSeries.accentColorValue)
                            : Colors.amberAccent)
                        .withValues(alpha: 0.65),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      limitedPromoSeries != null
                          ? _seriesIcon(limitedPromoSeries)
                          : Icons.auto_awesome,
                      color: limitedPromoSeries != null
                          ? Color(limitedPromoSeries.accentColorValue)
                          : Colors.amberAccent,
                      size: 20,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        limitedPromoSeries != null
                            ? "${limitedPromoSeries.name} is live! Tap to preview limited-time critters!"
                            : "Gacha-exclusive cute animals waiting in the Capsule Machine!",
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const Icon(
                      Icons.chevron_right,
                      color: Colors.amberAccent,
                      size: 20,
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildAvatarCard({
    required Shop shop,
    required String animal,
    required String displayName,
    required int? cost,
    required bool isOwn,
    required int coins,
    required List<String> selected,
    GachaRarity? rarity,
    String? seriesBadge,
    Color? seriesBadgeColor,
  }) {
    final bool isP1Selected = selected[0] == animal;
    final bool isP2Selected = selected[1] == animal;

    return Card(
      color: const Color(0xFF34495E),
      margin: const EdgeInsets.symmetric(vertical: 4),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: rarity != null
            ? BorderSide(
                color: Color(rarity.colorValue).withValues(alpha: 0.55),
                width: 1.2,
              )
            : BorderSide.none,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        child: Row(
          children: [
            Expanded(
              child: InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () => _openAnimalPreview(animal),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Row(
                    children: [
                      Tooltip(
                        message: "View splash art",
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            Image.asset(
                              shop.getIconImagePath(animal),
                              width: 44,
                              height: 44,
                              errorBuilder: (_, _, _) => const Icon(
                                Icons.pets,
                                color: Colors.white,
                                size: 32,
                              ),
                            ),
                            Positioned(
                              right: -2,
                              bottom: -2,
                              child: Container(
                                padding: const EdgeInsets.all(2),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF1F2D3A)
                                      .withValues(alpha: 0.9),
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: Colors.white30,
                                    width: 0.8,
                                  ),
                                ),
                                child: const Icon(
                                  Icons.zoom_in,
                                  color: Colors.white70,
                                  size: 10,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Wrap(
                              spacing: 5,
                              runSpacing: 2,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(
                                  displayName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 14.5,
                                  ),
                                ),
                                if (rarity != null)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 5,
                                      vertical: 1.5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Color(rarity.colorValue)
                                          .withValues(alpha: 0.22),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      rarity.label,
                                      style: TextStyle(
                                        color: Color(rarity.colorValue),
                                        fontSize: 9,
                                        fontWeight: FontWeight.w900,
                                      ),
                                    ),
                                  ),
                                if (seriesBadge != null)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 5,
                                      vertical: 1.5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: (seriesBadgeColor ??
                                              Colors.redAccent)
                                          .withValues(alpha: 0.25),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      seriesBadge,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 8.5,
                                        fontWeight: FontWeight.w900,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 2),
                            if (!isOwn && cost != null)
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(Icons.monetization_on,
                                      color: Colors.amber, size: 13),
                                  const SizedBox(width: 3),
                                  Text(
                                    "$cost coins",
                                    style: const TextStyle(
                                      color: Colors.amberAccent,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              )
                            else
                              const Text(
                                "Unlocked",
                                style: TextStyle(
                                  color: Colors.greenAccent,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 6),
            if (!isOwn && cost != null)
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF27AE60),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  minimumSize: const Size(54, 34),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                onPressed: coins >= cost
                    ? () {
                        if (shop.makePurchase(animal)) {
                          SoundService.instance.play("bonus", haptic: true);
                          _notifyChanged();
                        }
                      }
                    : null,
                child: const Text(
                  "BUY",
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 12.5,
                  ),
                ),
              )
            else
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text(
                        "P1",
                        style: TextStyle(
                          color: Colors.cyan,
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Checkbox(
                        value: isP1Selected,
                        activeColor: Colors.cyan,
                        visualDensity: VisualDensity.compact,
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        onChanged: (val) async {
                          if (val == true) {
                            await _equipAnimal(0, animal);
                          }
                        },
                      ),
                    ],
                  ),
                  const SizedBox(width: 4),
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text(
                        "P2",
                        style: TextStyle(
                          color: Colors.orange,
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Checkbox(
                        value: isP2Selected,
                        activeColor: Colors.orange,
                        visualDensity: VisualDensity.compact,
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        onChanged: (val) async {
                          if (val == true) {
                            await _equipAnimal(1, animal);
                          }
                        },
                      ),
                    ],
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  // ============================================================================
  // TAB 2: PLAYABLE BOARD BACKGROUNDS
  // ============================================================================
  Widget _buildBoardsTab(Shop shop, int coins) {
    final activeBgId = shop.getSelectedBackgroundId();

    return ListView.builder(
      padding: const EdgeInsets.only(top: 2, bottom: 6),
      itemCount: Shop.boardBackgrounds.length,
      itemBuilder: (context, idx) {
        final bg = Shop.boardBackgrounds[idx];
        final isOwned = shop.isBackgroundUnlocked(bg.id);
        final isEquipped = activeBgId == bg.id;
        final accent = Color(bg.previewAccentValue);

        return Card(
          color: const Color(0xFF34495E),
          margin: const EdgeInsets.symmetric(vertical: 4.5),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: isEquipped
                ? const BorderSide(color: Color(0xFF56AFC1), width: 2)
                : BorderSide.none,
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: Row(
              children: [
                Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () => showBoardPreviewDialog(
                      context,
                      background: bg,
                      onChanged: _notifyChanged,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Row(
                        children: [
                          Tooltip(
                            message: "Preview board",
                            child: Stack(
                              clipBehavior: Clip.none,
                              children: [
                                Container(
                                  width: 54,
                                  height: 54,
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(
                                      color: isEquipped
                                          ? const Color(0xFF56AFC1)
                                          : Colors.white24,
                                      width: isEquipped ? 2 : 1,
                                    ),
                                  ),
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(8.5),
                                    child: Image.asset(
                                      bg.assetPath,
                                      fit: BoxFit.cover,
                                      gaplessPlayback: true,
                                      errorBuilder: (_, _, _) =>
                                          Container(color: accent),
                                    ),
                                  ),
                                ),
                                if (bg.particleStyle !=
                                    BoardParticleStyle.none)
                                  Positioned(
                                    right: 3,
                                    top: 3,
                                    child: Container(
                                      padding: const EdgeInsets.all(2),
                                      decoration: BoxDecoration(
                                        color: Colors.black
                                            .withValues(alpha: 0.68),
                                        shape: BoxShape.circle,
                                      ),
                                      child: const Icon(
                                        Icons.auto_awesome,
                                        color: Colors.amberAccent,
                                        size: 10,
                                      ),
                                    ),
                                  ),
                                Positioned(
                                  right: -2,
                                  bottom: -2,
                                  child: Container(
                                    padding: const EdgeInsets.all(2),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF1F2D3A)
                                          .withValues(alpha: 0.92),
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color: Colors.white30,
                                        width: 0.8,
                                      ),
                                    ),
                                    child: const Icon(
                                      Icons.zoom_in,
                                      color: Colors.white70,
                                      size: 10,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  bg.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 14,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  bg.subtitle,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white70,
                                    fontSize: 11,
                                    height: 1.2,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                if (!isOwned)
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(Icons.monetization_on,
                                          color: Colors.amber, size: 13),
                                      const SizedBox(width: 3),
                                      Text(
                                        "${bg.cost} coins",
                                        style: const TextStyle(
                                          color: Colors.amberAccent,
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ],
                                  )
                                else
                                  Text(
                                    isEquipped
                                        ? "Equipped on Game Board"
                                        : "Owned",
                                    style: TextStyle(
                                      color: isEquipped
                                          ? const Color(0xFF7DD3FC)
                                          : Colors.greenAccent,
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                if (!isOwned)
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF27AE60),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 11, vertical: 8),
                      minimumSize: const Size(54, 34),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    onPressed: coins >= bg.cost
                        ? () {
                            if (shop.purchaseBackground(bg.id)) {
                              SoundService.instance.play("bonus", haptic: true);
                              _notifyChanged();
                            }
                          }
                        : null,
                    child: const Text(
                      "BUY",
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                      ),
                    ),
                  )
                else if (isEquipped)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                    decoration: BoxDecoration(
                      color: const Color(0xFF56AFC1).withValues(alpha: 0.25),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0xFF56AFC1)),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.check, color: Colors.cyanAccent, size: 14),
                        SizedBox(width: 3),
                        Text(
                          "ON",
                          style: TextStyle(
                            color: Colors.cyanAccent,
                            fontWeight: FontWeight.bold,
                            fontSize: 11.5,
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF56AFC1),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 8),
                      minimumSize: const Size(54, 34),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    onPressed: () {
                      shop.selectBackground(bg.id);
                      SoundService.instance.play("tap");
                      _notifyChanged();
                    },
                    child: const Text(
                      "USE",
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  // ============================================================================
  // TAB 3: MULTI-SERIES & LIMITED-TIME GACHA CAPSULE MACHINE
  // ============================================================================
  Widget _buildGachaTab(
    Shop shop,
    int coins,
    List<GachaSeries> activeSeries,
  ) {
    if (activeSeries.isEmpty) {
      return const Center(
        child: Text(
          "No active Gacha series right now.",
          style: TextStyle(color: Colors.white70),
        ),
      );
    }

    final series = activeSeries.firstWhere(
      (s) => s.id == _selectedSeriesId,
      orElse: () => activeSeries.first,
    );
    final nowUtc = DateTime.now().toUtc();
    final remainingLabel = series.formatRemainingAt(nowUtc);

    final unlockedCount =
        shop.getUnlockedGachaAnimals(seriesId: series.id).length;
    final totalCount = series.animals.length;
    final isComplete = shop.isGachaComplete(seriesId: series.id);
    final pity = shop.getGachaPity(seriesId: series.id);
    final nextOddsPct =
        (shop.getNextGachaNewAnimalChance(seriesId: series.id) * 100).round();
    final isSoftPity = shop.isSoftPityActive(seriesId: series.id);
    final isHardPity = shop.isNextPullHardPity(seriesId: series.id);
    final selected = shop.getSelectedAnimals();

    final primaryAccent = Color(series.accentColorValue);
    final secondaryAccent = Color(series.secondaryColorValue);

    return SingleChildScrollView(
      padding: const EdgeInsets.only(top: 2, bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Series Banner Selector (automatically adapts for 2 or 3+ active series!)
          if (activeSeries.length > 1) ...[
            _buildSeriesSelector(shop, activeSeries, series.id, nowUtc),
            const SizedBox(height: 8),
          ],

          // Capsule Machine Hero & Pity Meter Card
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: series.isLimitedTime
                    ? [
                        Color.lerp(const Color(0xFF1F2D3A), primaryAccent, 0.22)!,
                        const Color(0xFF1F2F3B),
                      ]
                    : const [Color(0xFF1F2D3A), Color(0xFF283B4D)],
              ),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: isHardPity
                    ? Colors.amberAccent
                    : series.isLimitedTime
                        ? primaryAccent.withValues(alpha: 0.78)
                        : isSoftPity
                            ? Colors.orangeAccent.withValues(alpha: 0.8)
                            : const Color(0xFF56AFC1).withValues(alpha: 0.45),
                width: (isHardPity || series.isLimitedTime) ? 1.6 : 1.2,
              ),
            ),
            child: Column(
              children: [
                if (series.isLimitedTime && remainingLabel != null) ...[
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2.5,
                        ),
                        decoration: BoxDecoration(
                          color: primaryAccent.withValues(alpha: 0.28),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: primaryAccent.withValues(alpha: 0.8),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(_seriesIcon(series),
                                color: Colors.white, size: 11),
                            const SizedBox(width: 4),
                            Text(
                              "LIMITED ${series.badgeLabel ?? 'EVENT'}",
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 9.5,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 0.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.schedule,
                                  color: secondaryAccent,
                                  size: 12,
                                ),
                                const SizedBox(width: 3),
                                Text(
                                  remainingLabel,
                                  style: TextStyle(
                                    color: secondaryAccent,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                ],
                Row(
                  children: [
                    // Animated capsule icon
                    AnimatedBuilder(
                      animation: _shakeController,
                      builder: (_, child) {
                        final t = _shakeController.value;
                        final angle =
                            _isPulling ? sin(t * pi * 10) * 0.24 : 0.0;
                        final lift = _isPulling ? -sin(t * pi) * 6.0 : 0.0;
                        return Transform.translate(
                          offset: Offset(0, lift),
                          child: Transform.rotate(angle: angle, child: child),
                        );
                      },
                      child: Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [primaryAccent, secondaryAccent],
                            stops: const [0.48, 0.52],
                          ),
                          border: Border.all(color: Colors.white, width: 2.2),
                          boxShadow: [
                            BoxShadow(
                              color: primaryAccent.withValues(alpha: 0.35),
                              blurRadius: 10,
                            ),
                          ],
                        ),
                        child: Center(
                          child: Icon(
                            _seriesIcon(series),
                            color: const Color(0xFF1F2D3A),
                            size: 22,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  series.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w900,
                                    fontSize: 14.5,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.white12,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  "$unlockedCount/$totalCount",
                                  style: const TextStyle(
                                    color: Colors.amberAccent,
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            isComplete
                                ? "All friends in this series collected!"
                                : isHardPity
                                    ? "HARD PITY READY • 100% NEW animal!"
                                    : isSoftPity
                                        ? "Soft Pity Active • $nextOddsPct% NEW animal!"
                                        : "$nextOddsPct% NEW animal • Soft pity at ${series.softPityStart}",
                            style: TextStyle(
                              color: isComplete
                                  ? Colors.greenAccent
                                  : isHardPity
                                      ? Colors.amberAccent
                                      : isSoftPity
                                          ? Colors.orangeAccent
                                          : Colors.white70,
                              fontSize: 11.5,
                              fontWeight: (isHardPity || isSoftPity)
                                  ? FontWeight.bold
                                  : FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),

                if (!isComplete) ...[
                  const SizedBox(height: 10),
                  // Series-specific Pity Meter Bar
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        "Pity",
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.78),
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerRight,
                          child: Text(
                            "$pity / ${series.hardPity} • New at ${series.hardPity}",
                            maxLines: 1,
                            style: TextStyle(
                              color: isHardPity
                                  ? Colors.amberAccent
                                  : Colors.cyanAccent,
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 5),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: LinearProgressIndicator(
                      value: pity / series.hardPity,
                      minHeight: 8,
                      backgroundColor: Colors.white12,
                      valueColor: AlwaysStoppedAnimation<Color>(
                        isHardPity
                            ? const Color(0xFFFBBF24)
                            : isSoftPity
                                ? const Color(0xFFFB923C)
                                : series.isLimitedTime
                                    ? primaryAccent
                                    : const Color(0xFF56AFC1),
                      ),
                    ),
                  ),
                ],

                const SizedBox(height: 11),

                // Primary Pull Button (or Collection Complete Banner)
                if (isComplete)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      vertical: 10,
                      horizontal: 12,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFF27AE60).withValues(alpha: 0.22),
                      borderRadius: BorderRadius.circular(11),
                      border: Border.all(color: Colors.greenAccent),
                    ),
                    child: const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.emoji_events,
                            color: Colors.amberAccent, size: 18),
                        SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            "SERIES COMPLETE!",
                            style: TextStyle(
                              color: Colors.greenAccent,
                              fontWeight: FontWeight.w900,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ],
                    ),
                  )
                else ...[
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: isHardPity
                            ? const Color(0xFFD97706)
                            : series.isLimitedTime
                                ? primaryAccent
                                : const Color(0xFF27AE60),
                        foregroundColor: Colors.white,
                        disabledBackgroundColor: Colors.white12,
                        padding: const EdgeInsets.symmetric(
                            vertical: 11, horizontal: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(11),
                        ),
                      ),
                      onPressed: (!_isPulling && coins >= series.pullCost)
                          ? () => _triggerGachaPull(series)
                          : null,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              _isPulling
                                  ? Icons.hourglass_top
                                  : series.isLimitedTime
                                      ? Icons.card_giftcard
                                      : Icons.auto_awesome,
                              size: 18,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              _isPulling
                                  ? "OPENING CAPSULE..."
                                  : "OPEN CAPSULE • ${series.pullCost}",
                              style: const TextStyle(
                                fontWeight: FontWeight.w900,
                                fontSize: 13.5,
                              ),
                            ),
                            if (!_isPulling) ...[
                              const SizedBox(width: 4),
                              const Icon(
                                Icons.monetization_on,
                                color: Color(0xFFFDE68A),
                                size: 16,
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                  if (coins < series.pullCost)
                    Padding(
                      padding: const EdgeInsets.only(top: 5),
                      child: Text(
                        "Need ${series.pullCost - coins} more coins — complete Daily Quests or matches!",
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.white60,
                          fontSize: 11,
                        ),
                      ),
                    ),
                ],
              ],
            ),
          ),

          const SizedBox(height: 10),

          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: Text(
              series.isLimitedTime
                  ? "${series.badgeLabel ?? 'LIMITED'} POOL (KEEP FOREVER • TAP TO PREVIEW)"
                  : "EXCLUSIVE POOL (TAP ANY CRITTER TO PREVIEW)",
              style: const TextStyle(
                color: Colors.white70,
                fontSize: 10.5,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.6,
              ),
            ),
          ),
          const SizedBox(height: 6),

          // 3x2 Responsive Grid of this Series' Exclusive Animals
          LayoutBuilder(
            builder: (context, constraints) {
              final int cols = constraints.maxWidth < 260 ? 2 : 3;
              final double spacing = 7.0;
              final double itemW =
                  (constraints.maxWidth - spacing * (cols - 1)) / cols;

              return Wrap(
                spacing: spacing,
                runSpacing: spacing,
                children: series.animals.map((g) {
                  final owned = shop.isUnlocked(g.id);
                  final isP1 = selected[0] == g.id;
                  final rarityColor = Color(g.rarity.colorValue);

                  return SizedBox(
                    width: itemW,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(11),
                      onTap: () => _openAnimalPreview(g.id),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: owned
                              ? const Color(0xFF34495E)
                              : const Color(0xFF22313F),
                          borderRadius: BorderRadius.circular(11),
                          border: Border.all(
                            color: isP1
                                ? Colors.cyanAccent
                                : owned
                                    ? rarityColor.withValues(alpha: 0.75)
                                    : Colors.white12,
                            width: isP1 ? 2 : 1.1,
                          ),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 5,
                                vertical: 1.5,
                              ),
                              decoration: BoxDecoration(
                                color: rarityColor.withValues(alpha: 0.18),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                g.rarity.label,
                                style: TextStyle(
                                  color: rarityColor,
                                  fontSize: 8.5,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 0.4,
                                ),
                              ),
                            ),
                            const SizedBox(height: 5),
                            Stack(
                              clipBehavior: Clip.none,
                              alignment: Alignment.center,
                              children: [
                                Opacity(
                                  opacity: owned ? 1.0 : 0.65,
                                  child: Image.asset(
                                    shop.getIconImagePath(g.id),
                                    width: 48,
                                    height: 48,
                                    errorBuilder: (_, _, _) => const Icon(
                                      Icons.pets,
                                      color: Colors.white54,
                                      size: 32,
                                    ),
                                  ),
                                ),
                                Positioned(
                                  right: -3,
                                  bottom: -2,
                                  child: Container(
                                    padding: const EdgeInsets.all(3),
                                    decoration: BoxDecoration(
                                      color: Colors.black.withValues(
                                          alpha: 0.78),
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color: (owned
                                                ? Colors.white38
                                                : rarityColor)
                                            .withValues(alpha: 0.75),
                                        width: 0.9,
                                      ),
                                    ),
                                    child: Icon(
                                      owned
                                          ? Icons.zoom_in
                                          : Icons.lock_outline,
                                      color: Colors.white,
                                      size: 11,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              g.displayName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: owned ? Colors.white : Colors.white60,
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              isP1
                                  ? "P1 Active"
                                  : owned
                                      ? "Owned"
                                      : series.isLimitedTime
                                          ? "Limited"
                                          : "Gacha Only",
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: isP1
                                    ? Colors.cyanAccent
                                    : owned
                                        ? Colors.greenAccent
                                        : series.isLimitedTime
                                            ? primaryAccent.withValues(
                                                alpha: 0.85)
                                            : Colors.white38,
                                fontSize: 9.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }).toList(),
              );
            },
          ),

          const SizedBox(height: 10),
          _buildGachaOddsCard(
            series,
            hasMultipleSeries: activeSeries.length > 1,
          ),
        ],
      ),
    );
  }

  Widget _buildGachaOddsCard(
    GachaSeries series, {
    required bool hasMultipleSeries,
  }) {
    final softRange = series.hardPity - 1 > series.softPityStart
        ? "pulls ${series.softPityStart}–${series.hardPity - 1}"
        : "pull ${series.softPityStart}";

    return Container(
      padding: const EdgeInsets.fromLTRB(11, 9, 11, 9),
      decoration: BoxDecoration(
        color: Colors.black26,
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: Colors.white10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.info_outline, color: Colors.white60, size: 13),
              SizedBox(width: 5),
              Text(
                "CAPSULE ODDS & PITY",
                style: TextStyle(
                  color: Colors.white70,
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.7,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          _buildOddsRow(
            icon: Icons.casino_outlined,
            iconColor: Colors.cyanAccent,
            label: "Base Odds",
            highlight: "20% NEW",
            detail: "(pulls 1–${series.softPityStart - 1})",
          ),
          const SizedBox(height: 4),
          _buildOddsRow(
            icon: Icons.trending_up,
            iconColor: Colors.orangeAccent,
            label: "Soft Pity",
            highlight: "35% → 55% → 75%",
            detail: "($softRange)",
          ),
          const SizedBox(height: 4),
          _buildOddsRow(
            icon: Icons.stars,
            iconColor: Colors.amberAccent,
            label: "Hard Pity",
            highlight: "100% NEW",
            detail: "at pull ${series.hardPity}",
          ),
          const SizedBox(height: 4),
          _buildOddsRow(
            icon: Icons.monetization_on_outlined,
            iconColor: const Color(0xFFFDE68A),
            label: "On Miss",
            highlight: "10–22 coins back",
            detail: "& +1 pity",
          ),
          if (hasMultipleSeries) ...[
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 5),
              child: Divider(color: Colors.white12, height: 1),
            ),
            const Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.layers_outlined, color: Colors.white54, size: 13),
                SizedBox(width: 6),
                Expanded(
                  child: Text(
                    "Each Gacha series tracks its own pity counter.",
                    style: TextStyle(
                      color: Colors.white60,
                      fontSize: 10.5,
                      height: 1.25,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildOddsRow({
    required IconData icon,
    required Color iconColor,
    required String label,
    required String highlight,
    required String detail,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 1),
          child: Icon(icon, color: iconColor, size: 13),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text.rich(
            TextSpan(
              style: const TextStyle(
                color: Colors.white70,
                fontSize: 11,
                height: 1.25,
              ),
              children: [
                TextSpan(
                  text: "$label: ",
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                TextSpan(
                  text: highlight,
                  style: TextStyle(
                    color: iconColor,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                TextSpan(
                  text: " $detail",
                  style: const TextStyle(color: Colors.white60),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSeriesSelector(
    Shop shop,
    List<GachaSeries> activeSeries,
    String currentSeriesId,
    DateTime nowUtc,
  ) {
    Widget buildChip(GachaSeries s) {
      final selected = s.id == currentSeriesId;
      final accent = Color(s.accentColorValue);
      final rem = s.formatRemainingAt(nowUtc);

      return InkWell(
        borderRadius: BorderRadius.circular(11),
        onTap: () {
          if (_isPulling || s.id == _selectedSeriesId) return;
          SoundService.instance.play("tap");
          setState(() => _selectedSeriesId = s.id);
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(
            color: selected
                ? accent.withValues(alpha: 0.25)
                : const Color(0xFF1F2D3A),
            borderRadius: BorderRadius.circular(11),
            border: Border.all(
              color: selected ? accent : Colors.white12,
              width: selected ? 1.6 : 1.0,
            ),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  _seriesIcon(s),
                  size: 14,
                  color: selected ? Colors.white : accent,
                ),
                const SizedBox(width: 5),
                Text(
                  s.shortName,
                  style: TextStyle(
                    color: selected ? Colors.white : Colors.white70,
                    fontWeight: FontWeight.w800,
                    fontSize: 12,
                  ),
                ),
                if (s.isLimitedTime && rem != null) ...[
                  const SizedBox(width: 5),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                    decoration: BoxDecoration(
                      color: accent,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      rem,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 9,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    }

    if (activeSeries.length <= 2) {
      return Row(
        children: [
          for (int i = 0; i < activeSeries.length; i++) ...[
            if (i > 0) const SizedBox(width: 7),
            Expanded(child: buildChip(activeSeries[i])),
          ],
        ],
      );
    }

    return SizedBox(
      height: 36,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: activeSeries.length,
        separatorBuilder: (_, _) => const SizedBox(width: 7),
        itemBuilder: (_, idx) => buildChip(activeSeries[idx]),
      ),
    );
  }
}
