import 'package:flutter/material.dart';
import '../domain/shop.dart';
import '../domain/sound_service.dart';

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
    final isLinked = shop.getLinkedEmail() != null;

    return AlertDialog(
      backgroundColor: const Color(0xFF243442),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      titlePadding: const EdgeInsets.fromLTRB(20, 18, 16, 8),
      title: Row(
        children: [
          Image.asset(
            shop.getIconImagePath(selectedAvatar),
            width: 36,
            height: 36,
            errorBuilder: (_, __, ___) =>
                const Icon(Icons.person, color: Colors.cyanAccent, size: 32),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _editingName && !isLinked
                ? TextField(
                    controller: _nameCtrl,
                    autofocus: true,
                    maxLength: 18,
                    style: const TextStyle(color: Colors.white, fontSize: 16),
                    decoration: const InputDecoration(
                      isDense: true,
                      counterText: "",
                      hintText: "Nickname",
                      hintStyle: TextStyle(color: Colors.white54),
                    ),
                    onSubmitted: (val) {
                      shop.setGuestDisplayName(val);
                      shop.submitLeaderboardEntry();
                      setState(() => _editingName = false);
                    },
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              shop.getDisplayName(),
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 17,
                              ),
                            ),
                          ),
                          if (!isLinked)
                            IconButton(
                              padding: const EdgeInsets.only(left: 4),
                              constraints: const BoxConstraints(),
                              icon: const Icon(Icons.edit,
                                  color: Colors.cyanAccent, size: 16),
                              onPressed: () =>
                                  setState(() => _editingName = true),
                            ),
                        ],
                      ),
                      Text(
                        isLinked ? "Cloud Synced" : "Guest Profile",
                        style: TextStyle(
                          color: isLinked
                              ? Colors.greenAccent
                              : Colors.white54,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: const Color(0xFFF1C40F),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.monetization_on, color: Colors.black, size: 16),
                const SizedBox(width: 4),
                Text(
                  "${shop.getCoins()}",
                  style: const TextStyle(
                    color: Colors.black,
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_editingName && !isLinked)
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: () {
                      shop.setGuestDisplayName(_nameCtrl.text);
                      shop.submitLeaderboardEntry();
                      setState(() => _editingName = false);
                    },
                    child: const Text("Save Nickname",
                        style: TextStyle(color: Colors.cyanAccent)),
                  ),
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
                      "Best Streak", "${shop.getBestStreak()}🔥", Colors.pinkAccent),
                ],
              ),
              const SizedBox(height: 18),
              const Row(
                children: [
                  Icon(Icons.emoji_events, color: Colors.amberAccent, size: 18),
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
                        const Icon(Icons.check_circle,
                            color: Colors.greenAccent, size: 24)
                      else if (canClaim)
                        ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFFF1C40F),
                            foregroundColor: Colors.black,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                            minimumSize: const Size(64, 34),
                          ),
                          onPressed: () {
                            final earned = shop.claimQuest(quest.id);
                            if (earned > 0) {
                              SoundService.instance.play("bonus", haptic: true);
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
                        )
                      else
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.amber.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            "+${quest.rewardCoins}🪙",
                            style: const TextStyle(
                              color: Colors.amberAccent,
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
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
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text("CLOSE", style: TextStyle(color: Colors.white)),
        ),
      ],
    );
  }

  Widget _statTile(String label, String value, Color accent) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
        decoration: BoxDecoration(
          color: const Color(0xFF1B2731),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: accent.withValues(alpha: 0.25)),
        ),
        child: Column(
          children: [
            Text(
              value,
              style: TextStyle(
                color: accent,
                fontSize: 16,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: const TextStyle(color: Colors.white60, fontSize: 11),
            ),
          ],
        ),
      ),
    );
  }
}
