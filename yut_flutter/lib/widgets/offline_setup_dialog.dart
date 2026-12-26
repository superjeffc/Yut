import 'dart:math';
import 'package:flutter/material.dart';
import '../domain/computer.dart';
import '../domain/game_controller.dart';
import '../domain/shop.dart';
import 'animal_preview_dialog.dart';

const List<Color> kPlayerSeatColors = [
  Color(0xFF38BDF8), // P1 Cyan
  Color(0xFFFB923C), // P2 Orange
  Color(0xFF34D399), // P3 Emerald
  Color(0xFFC084FC), // P4 Orchid Purple
];

class SinglePlayerSetupResult {
  final AiDifficulty difficulty;
  final int targetScore;
  final int playerCount;
  const SinglePlayerSetupResult({
    required this.difficulty,
    required this.targetScore,
    this.playerCount = 2,
  });
}

class LocalTwoPlayerSetupResult {
  final String p1Name;
  final String p2Name;
  final int targetScore;
  final bool allowUndo;
  final int playerCount;
  final List<String> playerNames;
  final List<bool> isBots;
  final List<String> avatars;
  final AiDifficulty aiDifficulty;

  const LocalTwoPlayerSetupResult({
    required this.p1Name,
    required this.p2Name,
    required this.targetScore,
    required this.allowUndo,
    this.playerCount = 2,
    this.playerNames = const ["Player 1", "Player 2"],
    this.isBots = const [false, false],
    this.avatars = const ["Seal", "Penguin"],
    this.aiDifficulty = AiDifficulty.normal,
  });
}

Widget _playerCountSelector({
  required int playerCount,
  required ValueChanged<int> onChanged,
  List<String> labels = const ["2P (1v1)", "3P FFA", "4P FFA"],
}) {
  Widget pill(String label, int val, Color activeBg, Color activeFg) {
    final selected = playerCount == val;
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => onChanged(val),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
          decoration: BoxDecoration(
            color: selected ? activeBg : const Color(0xFF1B2731),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: selected ? activeBg : Colors.white24,
              width: selected ? 1.8 : 1,
            ),
          ),
          child: Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                maxLines: 1,
                style: TextStyle(
                  color: selected ? activeFg : Colors.white70,
                  fontWeight: FontWeight.bold,
                  fontSize: 12.5,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  return Row(
    children: [
      pill(labels[0], 2, const Color(0xFF56AFC1), Colors.white),
      const SizedBox(width: 6),
      pill(labels[1], 3, const Color(0xFF34D399), const Color(0xFF0E231D)),
      const SizedBox(width: 6),
      pill(labels[2], 4, const Color(0xFFC084FC), const Color(0xFF1F1131)),
    ],
  );
}

Widget _matchLengthSelector({
  required int targetScore,
  required ValueChanged<int> onChanged,
}) {
  Widget option(String label, int val, Color activeBg, Color activeFg) {
    final selected = targetScore == val;
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => onChanged(val),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 8),
          decoration: BoxDecoration(
            color: selected ? activeBg : const Color(0xFF1B2731),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: selected ? activeBg : Colors.white24,
              width: selected ? 1.8 : 1,
            ),
          ),
          child: Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                maxLines: 1,
                style: TextStyle(
                  color: selected ? activeFg : Colors.white70,
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  return Row(
    children: [
      option("Standard (4)", 4, const Color(0xFF56AFC1), Colors.white),
      const SizedBox(width: 8),
      option("Blitz (3)", 3, Colors.orangeAccent, Colors.black),
    ],
  );
}

Future<SinglePlayerSetupResult?> showSinglePlayerSetupDialog(
  BuildContext context,
) {
  final shop = Shop.instance;
  AiDifficulty selectedDiff = shop.getPreferredAiDifficulty();
  int targetScore = 4;
  int playerCount = 2;

  return showDialog<SinglePlayerSetupResult>(
    context: context,
    builder: (ctx) {
      return StatefulBuilder(
        builder: (ctx, setDialogState) {
          final rawUnlocked = shop.getUnlockedAvatars();
          final unlocked =
              rawUnlocked.isNotEmpty ? rawUnlocked : const ["Seal", "Penguin"];
          final selected = shop.getSelectedAnimals();
          final activeAvatars =
              GameController.resolveDistinctAvatars(selected, playerCount);
          final screenWidth = MediaQuery.of(ctx).size.width;
          final screenHeight = MediaQuery.of(ctx).size.height;

          return AlertDialog(
            backgroundColor: const Color(0xFF243442),
            insetPadding:
                const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
            ),
            titlePadding: const EdgeInsets.fromLTRB(18, 18, 18, 8),
            contentPadding: const EdgeInsets.fromLTRB(18, 8, 18, 8),
            title: const Row(
              children: [
                Icon(Icons.smart_toy, color: Colors.cyanAccent),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    "1 Player vs AI",
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            content: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: min(screenWidth - 48, 380),
                maxHeight: screenHeight * 0.68,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      "PLAYERS (FREE-FOR-ALL)",
                      style: TextStyle(
                        color: Colors.white60,
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 1.1,
                      ),
                    ),
                    const SizedBox(height: 8),
                    _playerCountSelector(
                      playerCount: playerCount,
                      onChanged: (v) => setDialogState(() => playerCount = v),
                      labels: const ["1v1 (2P)", "3P FFA", "4P FFA"],
                    ),
                    if (playerCount > 2) ...[
                      const SizedBox(height: 6),
                      Text(
                        "You vs ${playerCount - 1} AI rivals • +${playerCount - 2} bonus win coins!",
                        style: const TextStyle(
                          color: Colors.amberAccent,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),
                    const Text(
                      "AI DIFFICULTY",
                      style: TextStyle(
                        color: Colors.white60,
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 1.1,
                      ),
                    ),
                    const SizedBox(height: 8),
                    ...AiDifficulty.values.map((diff) {
                      final isSelected = selectedDiff == diff;
                      return GestureDetector(
                        onTap: () => setDialogState(() => selectedDiff = diff),
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: isSelected
                                ? const Color(0xFF56AFC1)
                                    .withValues(alpha: 0.25)
                                : const Color(0xFF1B2731),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: isSelected
                                  ? const Color(0xFF56AFC1)
                                  : Colors.white12,
                              width: isSelected ? 2 : 1,
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                diff == AiDifficulty.easy
                                    ? Icons.sentiment_satisfied_alt
                                    : (diff == AiDifficulty.normal
                                        ? Icons.psychology_alt
                                        : Icons.local_fire_department),
                                color: diff == AiDifficulty.hard
                                    ? Colors.orangeAccent
                                    : (diff == AiDifficulty.normal
                                        ? Colors.cyanAccent
                                        : Colors.greenAccent),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      diff.label,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.bold,
                                        fontSize: 15,
                                      ),
                                    ),
                                    Text(
                                      diff.subtitle,
                                      style: const TextStyle(
                                        color: Colors.white70,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (isSelected)
                                const Padding(
                                  padding: EdgeInsets.only(left: 6),
                                  child: Icon(Icons.check_circle,
                                      color: Colors.cyanAccent, size: 20),
                                ),
                            ],
                          ),
                        ),
                      );
                    }),
                    const SizedBox(height: 10),
                    const Text(
                      "MATCH LENGTH",
                      style: TextStyle(
                        color: Colors.white60,
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 1.1,
                      ),
                    ),
                    const SizedBox(height: 8),
                    _matchLengthSelector(
                      targetScore: targetScore,
                      onChanged: (v) => setDialogState(() => targetScore = v),
                    ),
                    if (unlocked.length >= 2) ...[
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Tooltip(
                            message: "View splash art",
                            child: GestureDetector(
                              onTap: () => showAnimalSplashPreviewDialog(
                                ctx,
                                animalId: activeAvatars[0],
                                onChanged: () => setDialogState(() {}),
                              ),
                              child: MouseRegion(
                                cursor: SystemMouseCursors.click,
                                child: Image.asset(
                                  shop.getIconImagePath(activeAvatars[0]),
                                  width: 28,
                                  height: 28,
                                  errorBuilder: (_, _, _) =>
                                      const Icon(Icons.pets, color: Colors.white),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              playerCount > 2
                                  ? "You: ${activeAvatars[0]} vs ${activeAvatars.sublist(1).join(', ')}"
                                  : "You: ${activeAvatars[0]}",
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 12,
                              ),
                            ),
                          ),
                          TextButton.icon(
                            style: TextButton.styleFrom(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 8),
                              visualDensity: VisualDensity.compact,
                            ),
                            icon: const Icon(Icons.swap_horiz,
                                color: Colors.cyanAccent, size: 18),
                            label: const Text(
                              "Swap",
                              style: TextStyle(color: Colors.cyanAccent),
                            ),
                            onPressed: () async {
                              shop.switchAvatars();
                              await shop.saveAvatars();
                              setDialogState(() {});
                            },
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child:
                    const Text("CANCEL", style: TextStyle(color: Colors.white70)),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF56AFC1),
                  foregroundColor: Colors.white,
                ),
                onPressed: () {
                  shop.setPreferredAiDifficulty(selectedDiff);
                  Navigator.pop(
                    ctx,
                    SinglePlayerSetupResult(
                      difficulty: selectedDiff,
                      targetScore: targetScore,
                      playerCount: playerCount,
                    ),
                  );
                },
                child: const Text(
                  "PLAY",
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
            ],
          );
        },
      );
    },
  );
}

Future<LocalTwoPlayerSetupResult?> showLocalTwoPlayerSetupDialog(
  BuildContext context,
) {
  final shop = Shop.instance;
  final nameCtrls = List.generate(
    4,
    (i) => TextEditingController(text: "Player ${i + 1}"),
  );
  int playerCount = 2;
  final List<bool> isBots = [false, false, false, false];
  AiDifficulty aiDifficulty = shop.getPreferredAiDifficulty();
  final List<String> seatAvatars = GameController.resolveDistinctAvatars(
    shop.getSelectedAnimals(),
    4,
  );
  int targetScore = 4;
  bool allowUndo = true;

  return showDialog<LocalTwoPlayerSetupResult>(
    context: context,
    builder: (ctx) {
      return StatefulBuilder(
        builder: (ctx, setDialogState) {
          final rawUnlocked = shop.getUnlockedAvatars();
          final List<String> pool = [
            ...(rawUnlocked.isNotEmpty
                ? rawUnlocked
                : const ["Seal", "Penguin"]),
          ];
          if (playerCount > 2) {
            for (final guest in const ["Seal", "Penguin", "Rabbit", "Bird"]) {
              if (!pool.contains(guest)) {
                pool.add(guest);
              }
            }
          }
          final bool anyBot = isBots.take(playerCount).any((b) => b);
          final screenWidth = MediaQuery.of(ctx).size.width;
          final screenHeight = MediaQuery.of(ctx).size.height;
          final bool compact = screenWidth < 370;

          Widget avatarPicker(int playerIdx, Color accent) {
            final current = pool.contains(seatAvatars[playerIdx])
                ? seatAvatars[playerIdx]
                : pool[playerIdx % pool.length];
            return Container(
              padding: EdgeInsets.symmetric(
                horizontal: compact ? 5 : 7,
                vertical: 2,
              ),
              decoration: BoxDecoration(
                color: const Color(0xFF1B2731),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: accent.withValues(alpha: 0.45)),
              ),
              child: DropdownButton<String>(
                value: current,
                isDense: true,
                dropdownColor: const Color(0xFF1B2731),
                underline: const SizedBox.shrink(),
                iconEnabledColor: accent,
                iconSize: compact ? 18 : 22,
                selectedItemBuilder: (_) => pool.map((animal) {
                  return Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Image.asset(
                        shop.getIconImagePath(animal),
                        width: 22,
                        height: 22,
                        errorBuilder: (_, _, _) =>
                            const Icon(Icons.pets, size: 18),
                      ),
                      if (!compact) ...[
                        const SizedBox(width: 4),
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 54),
                          child: Text(
                            shop.getAnimalDisplayName(animal),
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: accent,
                              fontSize: 11.5,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ],
                  );
                }).toList(),
                items: pool.map((animal) {
                  return DropdownMenuItem(
                    value: animal,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Image.asset(
                          shop.getIconImagePath(animal),
                          width: 22,
                          height: 22,
                          errorBuilder: (_, _, _) =>
                              const Icon(Icons.pets, size: 18),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          shop.getAnimalDisplayName(animal),
                          style: TextStyle(color: accent, fontSize: 13),
                        ),
                      ],
                    ),
                  );
                }).toList(),
                onChanged: (val) async {
                  if (val == null) return;
                  final prev = seatAvatars[playerIdx];
                  final existingIdx = seatAvatars.indexOf(val);
                  if (existingIdx != -1 && existingIdx != playerIdx) {
                    seatAvatars[existingIdx] = prev;
                  }
                  seatAvatars[playerIdx] = val;
                  if (playerCount == 2 &&
                      shop.isUnlocked(seatAvatars[0]) &&
                      shop.isUnlocked(seatAvatars[1])) {
                    shop.changeAvatar(0, seatAvatars[0]);
                    shop.changeAvatar(1, seatAvatars[1]);
                    await shop.saveAvatars();
                  }
                  setDialogState(() {});
                },
              ),
            );
          }

          Widget seatRow(int idx) {
            final accent = kPlayerSeatColors[idx % kPlayerSeatColors.length];
            final isBot = isBots[idx];
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: TextField(
                      controller: nameCtrls[idx],
                      maxLength: 14,
                      style: const TextStyle(color: Colors.white, fontSize: 13.5),
                      decoration: InputDecoration(
                        isDense: true,
                        labelText: isBot
                            ? "Player ${idx + 1} (AI)"
                            : "Player ${idx + 1}",
                        labelStyle: TextStyle(color: accent, fontSize: 12),
                        counterText: "",
                      ),
                    ),
                  ),
                  if (idx > 0) ...[
                    const SizedBox(width: 6),
                    InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () {
                        setDialogState(() {
                          final next = !isBots[idx];
                          isBots[idx] = next;
                          final cur = nameCtrls[idx].text.trim();
                          if (next && cur == "Player ${idx + 1}") {
                            nameCtrls[idx].text = "Bot $idx";
                          } else if (!next && cur == "Bot $idx") {
                            nameCtrls[idx].text = "Player ${idx + 1}";
                          }
                        });
                      },
                      child: Container(
                        height: 30,
                        padding: const EdgeInsets.symmetric(horizontal: 7),
                        decoration: BoxDecoration(
                          color: isBot
                              ? accent.withValues(alpha: 0.22)
                              : const Color(0xFF1B2731),
                          borderRadius: BorderRadius.circular(9),
                          border: Border.all(
                            color: isBot ? accent : Colors.white24,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              isBot ? Icons.smart_toy : Icons.person,
                              size: 14,
                              color: isBot ? accent : Colors.white70,
                            ),
                            const SizedBox(width: 3),
                            Text(
                              isBot ? "AI" : "P",
                              style: TextStyle(
                                color: isBot ? accent : Colors.white70,
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(width: 6),
                  avatarPicker(idx, accent),
                ],
              ),
            );
          }

          return AlertDialog(
            backgroundColor: const Color(0xFF243442),
            insetPadding:
                const EdgeInsets.symmetric(horizontal: 14, vertical: 18),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
            ),
            titlePadding: const EdgeInsets.fromLTRB(18, 18, 18, 8),
            contentPadding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            title: const Row(
              children: [
                Icon(Icons.people, color: Colors.amberAccent),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    "Local Pass & Play",
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            content: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: min(screenWidth - 40, 400),
                maxHeight: screenHeight * 0.68,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      "PLAYERS (FREE-FOR-ALL)",
                      style: TextStyle(
                        color: Colors.white60,
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 1.1,
                      ),
                    ),
                    const SizedBox(height: 8),
                    _playerCountSelector(
                      playerCount: playerCount,
                      onChanged: (v) => setDialogState(() => playerCount = v),
                    ),
                    const SizedBox(height: 12),
                    for (int i = 0; i < playerCount; i++) seatRow(i),
                    if (anyBot) ...[
                      const SizedBox(height: 4),
                      const Text(
                        "BOT DIFFICULTY",
                        style: TextStyle(
                          color: Colors.white60,
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 1.1,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: AiDifficulty.values.map((diff) {
                          final sel = aiDifficulty == diff;
                          return Expanded(
                            child: Padding(
                              padding: EdgeInsets.only(
                                right: diff == AiDifficulty.hard ? 0 : 6,
                              ),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(9),
                                onTap: () =>
                                    setDialogState(() => aiDifficulty = diff),
                                child: Container(
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 7),
                                  decoration: BoxDecoration(
                                    color: sel
                                        ? const Color(0xFF56AFC1)
                                        : const Color(0xFF1B2731),
                                    borderRadius: BorderRadius.circular(9),
                                    border: Border.all(
                                      color: sel
                                          ? const Color(0xFF56AFC1)
                                          : Colors.white24,
                                    ),
                                  ),
                                  child: Center(
                                    child: Text(
                                      diff.label,
                                      style: TextStyle(
                                        color: sel
                                            ? Colors.white
                                            : Colors.white70,
                                        fontSize: 12,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 10),
                    ],
                    const SizedBox(height: 4),
                    const Text(
                      "MATCH LENGTH",
                      style: TextStyle(
                        color: Colors.white60,
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 1.1,
                      ),
                    ),
                    const SizedBox(height: 8),
                    _matchLengthSelector(
                      targetScore: targetScore,
                      onChanged: (v) => setDialogState(() => targetScore = v),
                    ),
                    if (!anyBot) ...[
                      const SizedBox(height: 6),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        activeThumbColor: Colors.cyanAccent,
                        title: const Text(
                          "Allow Undo Move",
                          style: TextStyle(color: Colors.white, fontSize: 14),
                        ),
                        subtitle: const Text(
                          "Fix accidental taps in casual play",
                          style: TextStyle(color: Colors.white60, fontSize: 12),
                        ),
                        value: allowUndo,
                        onChanged: (v) => setDialogState(() => allowUndo = v),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child:
                    const Text("CANCEL", style: TextStyle(color: Colors.white70)),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF56AFC1),
                  foregroundColor: Colors.white,
                ),
                onPressed: () {
                  final names = List.generate(playerCount, (i) {
                    final txt = nameCtrls[i].text.trim();
                    if (txt.isNotEmpty) return txt;
                    return isBots[i] ? "Bot $i" : "Player ${i + 1}";
                  });
                  final bots = isBots.take(playerCount).toList();
                  final avatars = seatAvatars.take(playerCount).toList();
                  Navigator.pop(
                    ctx,
                    LocalTwoPlayerSetupResult(
                      p1Name: names[0],
                      p2Name: names[1],
                      targetScore: targetScore,
                      allowUndo: allowUndo && !anyBot,
                      playerCount: playerCount,
                      playerNames: names,
                      isBots: bots,
                      avatars: avatars,
                      aiDifficulty: aiDifficulty,
                    ),
                  );
                },
                child: const Text(
                  "START MATCH",
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
            ],
          );
        },
      );
    },
  );
}
