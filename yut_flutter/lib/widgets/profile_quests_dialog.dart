import 'dart:math';
import 'package:flutter/material.dart';
import '../domain/shop.dart';
import '../domain/sound_service.dart';
import 'animal_preview_dialog.dart';
import 'leaderboard_dialog.dart';

void showProfileAndQuestsDialog(
  BuildContext context, {
  VoidCallback? onCoinsChanged,
}) {
  showDialog(
    context: context,
    builder: (ctx) {
      return _ProfileQuestsDialog(onCoinsChanged: onCoinsChanged);
    },
  );
}

class _ProfileQuestsDialog extends StatefulWidget {
  final VoidCallback? onCoinsChanged;
  const _ProfileQuestsDialog({this.onCoinsChanged});

  @override
  State<_ProfileQuestsDialog> createState() => _ProfileQuestsDialogState();
}

class _ProfileQuestsDialogState extends State<_ProfileQuestsDialog> {
  late TextEditingController _nameCtrl;
  bool _editingName = false;
  String? _nameError;

  void _saveProfileUsername() {
    final err = Shop.validateUsername(_nameCtrl.text);
    if (err != null) {
      setState(() => _nameError = err);
      return;
    }
    final saved = Shop.instance.setFirstName(_nameCtrl.text);
    _nameCtrl.text = saved;
    Shop.instance.submitLeaderboardEntry();
    setState(() {
      _nameError = null;
      _editingName = false;
    });
  }

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: Shop.instance.getDisplayName());
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final shop = Shop.instance;
    final screenWidth = MediaQuery.of(context).size.width;
    final screenHeight = MediaQuery.of(context).size.height;
    final aiGames = shop.getGames();
    final aiWins = shop.getWins();
    final onlineGames = shop.getOnlineGames();
    final onlineWins = shop.getOnlineWins();
    final totalGames = aiGames + onlineGames;
    final totalWins = aiWins + onlineWins;
    final winRate = totalGames == 0
        ? "0%"
        : "${((totalWins / totalGames) * 100).round()}%";
    final selectedAvatar = shop.getSelectedAnimals().first;

    return AlertDialog(
      backgroundColor: const Color(0xFF243442),
      insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 20),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      titlePadding: const EdgeInsets.fromLTRB(16, 16, 14, 8),
      contentPadding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      title: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Tooltip(
            message: "View splash art",
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: () => showAnimalSplashPreviewDialog(
                context,
                animalId: selectedAvatar,
                onChanged: () {
                  if (mounted) setState(() {});
                  widget.onCoinsChanged?.call();
                },
              ),
              child: Image.asset(
                shop.getIconImagePath(selectedAvatar),
                width: 34,
                height: 34,
                errorBuilder: (_, _, _) => const Icon(
                  Icons.person,
                  color: Colors.cyanAccent,
                  size: 30,
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _editingName
                ? TextField(
                    controller: _nameCtrl,
                    autofocus: true,
                    maxLength: 16,
                    style: const TextStyle(color: Colors.white, fontSize: 15),
                    decoration: const InputDecoration(
                      isDense: true,
                      counterText: "",
                      hintText: "Username",
                      hintStyle: TextStyle(color: Colors.white54),
                    ),
                    onChanged: (_) {
                      if (_nameError != null) {
                        setState(() => _nameError = null);
                      }
                    },
                    onSubmitted: (_) => _saveProfileUsername(),
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              shop.getDisplayName(),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                              ),
                            ),
                          ),
                          InkWell(
                            borderRadius: BorderRadius.circular(12),
                            onTap: () {
                              _nameCtrl.text = shop.hasCustomFirstName()
                                  ? shop.getDisplayName()
                                  : "";
                              setState(() {
                                _nameError = null;
                                _editingName = true;
                              });
                            },
                            child: const Padding(
                              padding: EdgeInsets.all(4),
                              child: Icon(
                                Icons.edit,
                                color: Colors.cyanAccent,
                                size: 15,
                              ),
                            ),
                          ),
                        ],
                      ),
                      Text(
                        shop.isSyncEnabled()
                            ? "Synced via Key"
                            : "Local Profile",
                        style: TextStyle(
                          color: shop.isSyncEnabled()
                              ? Colors.greenAccent
                              : Colors.white54,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
            decoration: BoxDecoration(
              color: const Color(0xFFF1C40F),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.monetization_on, color: Colors.black, size: 15),
                const SizedBox(width: 4),
                Text(
                  "${shop.getCoins()}",
                  style: const TextStyle(
                    color: Colors.black,
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      content: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: min(screenWidth - 40, 420),
          maxHeight: screenHeight * 0.65,
        ),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_editingName)
                Row(
                  children: [
                    if (_nameError != null)
                      Expanded(
                        child: Text(
                          _nameError!,
                          style: const TextStyle(
                            color: Colors.redAccent,
                            fontSize: 11.5,
                          ),
                        ),
                      )
                    else
                      const Spacer(),
                    TextButton(
                      onPressed: _saveProfileUsername,
                      child: const Text(
                        "Save Username",
                        style: TextStyle(color: Colors.cyanAccent),
                      ),
                    ),
                  ],
                ),
              const Text(
                "CAREER STATS",
                style: TextStyle(
                  color: Colors.white60,
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1.2,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  _statTile("Games", "$totalGames", Colors.cyanAccent),
                  const SizedBox(width: 8),
                  _statTile("Wins", "$totalWins", Colors.greenAccent),
                  const SizedBox(width: 8),
                  _statTile("Win Rate", winRate, Colors.amberAccent),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  _statTile("Online", "$onlineWins/${onlineGames}W",
                      Colors.purpleAccent),
                  const SizedBox(width: 8),
                  _statTile("Hard AI", "${shop.getAiHardWins()}W",
                      Colors.orangeAccent),
                  const SizedBox(width: 8),
                  _statTile(
                    "Streak",
                    "${shop.getBestStreak()}",
                    Colors.pinkAccent,
                    trailingIcon: Icons.local_fire_department,
                  ),
                ],
              ),
              const SizedBox(height: 16),
              const Row(
                children: [
                  Icon(Icons.emoji_events, color: Colors.amberAccent, size: 17),
                  SizedBox(width: 6),
                  Text(
                    "DAILY QUESTS",
                    style: TextStyle(
                      color: Colors.amberAccent,
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 1.2,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              ...Shop.dailyQuests.map((quest) {
                final progress = shop.getQuestProgress(quest.id);
                final claimed = shop.isQuestClaimed(quest.id);
                final canClaim = shop.canClaimQuest(quest.id);
                final ratio = (progress / quest.target).clamp(0.0, 1.0);

                return Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1B2731),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: canClaim
                          ? Colors.amberAccent
                          : Colors.white.withValues(alpha: 0.08),
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              quest.title,
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 13,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              quest.description,
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 11,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Row(
                              children: [
                                Expanded(
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(4),
                                    child: LinearProgressIndicator(
                                      value: ratio,
                                      minHeight: 6,
                                      backgroundColor: Colors.white12,
                                      valueColor: AlwaysStoppedAnimation(
                                        claimed
                                            ? Colors.greenAccent
                                            : (canClaim
                                                ? Colors.amberAccent
                                                : Colors.cyanAccent),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  "$progress/${quest.target}",
                                  style: const TextStyle(
                                    color: Colors.white70,
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      if (claimed)
                        const SizedBox(
                          width: 58,
                          child: Center(
                            child: Icon(Icons.check_circle,
                                color: Colors.greenAccent, size: 24),
                          ),
                        )
                      else if (canClaim)
                        SizedBox(
                          width: 58,
                          height: 32,
                          child: ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFFF1C40F),
                              foregroundColor: Colors.black,
                              padding: EdgeInsets.zero,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            onPressed: () {
                              final earned = shop.claimQuest(quest.id);
                              if (earned > 0) {
                                SoundService.instance
                                    .play("bonus", haptic: true);
                                widget.onCoinsChanged?.call();
                                setState(() {});
                              }
                            },
                            child: Text(
                              "+${quest.rewardCoins}",
                              style: const TextStyle(
                                fontWeight: FontWeight.w900,
                                fontSize: 13,
                              ),
                            ),
                          ),
                        )
                      else
                        Container(
                          constraints: const BoxConstraints(minWidth: 58),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.amber.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.monetization_on,
                                  color: Colors.amberAccent,
                                  size: 13,
                                ),
                                const SizedBox(width: 3),
                                Text(
                                  "+${quest.rewardCoins}",
                                  style: const TextStyle(
                                    color: Colors.amberAccent,
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                );
              }),
            ],
          ),
        ),
      ),
      actions: [
        TextButton.icon(
          onPressed: () {
            SoundService.instance.play("tap");
            Navigator.pop(context);
            showLeaderboardDialog(context);
          },
          icon: const Icon(Icons.leaderboard,
              color: Colors.amberAccent, size: 18),
          label: const Text(
            "LEADERBOARD",
            style: TextStyle(
              color: Colors.amberAccent,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text("CLOSE", style: TextStyle(color: Colors.white)),
        ),
      ],
    );
  }

  Widget _statTile(
    String label,
    String value,
    Color accent, {
    IconData? trailingIcon,
  }) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 6),
        decoration: BoxDecoration(
          color: const Color(0xFF1B2731),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: accent.withValues(alpha: 0.25)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    value,
                    maxLines: 1,
                    style: TextStyle(
                      color: accent,
                      fontSize: 15,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  if (trailingIcon != null) ...[
                    const SizedBox(width: 2),
                    Icon(trailingIcon, color: accent, size: 15),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                maxLines: 1,
                style: const TextStyle(color: Colors.white60, fontSize: 11),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
