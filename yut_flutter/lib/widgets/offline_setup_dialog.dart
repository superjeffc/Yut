import 'dart:math';
import 'package:flutter/material.dart';
import '../domain/computer.dart';
import '../domain/shop.dart';
import 'animal_preview_dialog.dart';

class SinglePlayerSetupResult {
  final AiDifficulty difficulty;
  final int targetScore;
  const SinglePlayerSetupResult({
    required this.difficulty,
    required this.targetScore,
  });
}

class LocalTwoPlayerSetupResult {
  final String p1Name;
  final String p2Name;
  final int targetScore;
  final bool allowUndo;

  const LocalTwoPlayerSetupResult({
    required this.p1Name,
    required this.p2Name,
    required this.targetScore,
    required this.allowUndo,
  });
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

  return showDialog<SinglePlayerSetupResult>(
    context: context,
    builder: (ctx) {
      return StatefulBuilder(
        builder: (ctx, setDialogState) {
          final rawUnlocked = shop.getUnlockedAvatars();
          final unlocked =
              rawUnlocked.isNotEmpty ? rawUnlocked : const ["Seal", "Penguin"];
          final selected = shop.getSelectedAnimals();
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
                maxHeight: screenHeight * 0.65,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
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
                                animalId: selected[0],
                                onChanged: () => setDialogState(() {}),
                              ),
                              child: MouseRegion(
                                cursor: SystemMouseCursors.click,
                                child: Image.asset(
                                  shop.getIconImagePath(selected[0]),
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
                              "You: ${selected[0]}",
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 12.5,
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
  final p1Ctrl = TextEditingController(text: "Player 1");
  final p2Ctrl = TextEditingController(text: "Player 2");
  int targetScore = 4;
  bool allowUndo = true;

  return showDialog<LocalTwoPlayerSetupResult>(
    context: context,
    builder: (ctx) {
      return StatefulBuilder(
        builder: (ctx, setDialogState) {
          final rawUnlocked = shop.getUnlockedAvatars();
          final unlocked =
              rawUnlocked.isNotEmpty ? rawUnlocked : const ["Seal", "Penguin"];
          final selected = shop.getSelectedAnimals();
          final screenWidth = MediaQuery.of(ctx).size.width;
          final screenHeight = MediaQuery.of(ctx).size.height;

          Widget avatarPicker(int playerIdx, Color accent) {
            final current = unlocked.contains(selected[playerIdx])
                ? selected[playerIdx]
                : unlocked.first;
            return Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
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
                selectedItemBuilder: (_) => unlocked.map((animal) {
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
                      const SizedBox(width: 4),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 62),
                        child: Text(
                          animal,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: accent,
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  );
                }).toList(),
                items: unlocked.map((animal) {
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
                          animal,
                          style: TextStyle(color: accent, fontSize: 13),
                        ),
                      ],
                    ),
                  );
                }).toList(),
                onChanged: (val) async {
                  if (val == null) return;
                  final otherIdx = (playerIdx + 1) % 2;
                  if (selected[otherIdx] == val) {
                    shop.switchAvatars();
                  } else {
                    shop.changeAvatar(playerIdx, val);
                  }
                  await shop.saveAvatars();
                  setDialogState(() {});
                },
              ),
            );
          }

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
                maxWidth: min(screenWidth - 48, 380),
                maxHeight: screenHeight * 0.65,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          child: TextField(
                            controller: p1Ctrl,
                            maxLength: 14,
                            style: const TextStyle(
                                color: Colors.white, fontSize: 14),
                            decoration: const InputDecoration(
                              isDense: true,
                              labelText: "Player 1",
                              labelStyle: TextStyle(color: Colors.cyanAccent),
                              counterText: "",
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        avatarPicker(0, Colors.cyanAccent),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          child: TextField(
                            controller: p2Ctrl,
                            maxLength: 14,
                            style: const TextStyle(
                                color: Colors.white, fontSize: 14),
                            decoration: const InputDecoration(
                              isDense: true,
                              labelText: "Player 2",
                              labelStyle: TextStyle(color: Colors.orangeAccent),
                              counterText: "",
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        avatarPicker(1, Colors.orangeAccent),
                      ],
                    ),
                    const SizedBox(height: 16),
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
                    const SizedBox(height: 8),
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
                  Navigator.pop(
                    ctx,
                    LocalTwoPlayerSetupResult(
                      p1Name: p1Ctrl.text.trim().isEmpty
                          ? "Player 1"
                          : p1Ctrl.text.trim(),
                      p2Name: p2Ctrl.text.trim().isEmpty
                          ? "Player 2"
                          : p2Ctrl.text.trim(),
                      targetScore: targetScore,
                      allowUndo: allowUndo,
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
