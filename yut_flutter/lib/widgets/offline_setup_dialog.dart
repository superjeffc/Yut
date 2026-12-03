import 'package:flutter/material.dart';
import '../domain/computer.dart';
import '../domain/shop.dart';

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
          final unlocked = shop.getUnlockedAvatars();
          final selected = shop.getSelectedAnimals();

          return AlertDialog(
            backgroundColor: const Color(0xFF243442),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
            ),
            title: const Row(
              children: [
                Icon(Icons.smart_toy, color: Colors.cyanAccent),
                SizedBox(width: 10),
                Text(
                  "1 Player vs AI",
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            content: SingleChildScrollView(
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
                              ? const Color(0xFF56AFC1).withValues(alpha: 0.25)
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
                              const Icon(Icons.check_circle,
                                  color: Colors.cyanAccent, size: 20),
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
                  Row(
                    children: [
                      Expanded(
                        child: ChoiceChip(
                          label: const Center(child: Text("Standard (4)")),
                          selected: targetScore == 4,
                          selectedColor: const Color(0xFF56AFC1),
                          labelStyle: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                          ),
                          onSelected: (_) =>
                              setDialogState(() => targetScore = 4),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: ChoiceChip(
                          label: const Center(child: Text("Blitz (3)")),
                          selected: targetScore == 3,
                          selectedColor: Colors.orangeAccent,
                          labelStyle: TextStyle(
                            color: targetScore == 3 ? Colors.black : Colors.white,
                            fontWeight: FontWeight.bold,
                          ),
                          onSelected: (_) =>
                              setDialogState(() => targetScore = 3),
                        ),
                      ),
                    ],
                  ),
                  if (unlocked.length >= 2) ...[
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            Image.asset(
                              shop.getIconImagePath(selected[0]),
                              width: 30,
                              height: 30,
                              errorBuilder: (_, __, ___) =>
                                  const Icon(Icons.pets, color: Colors.white),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              "You: ${selected[0]}",
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                        TextButton.icon(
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
          final unlocked = shop.getUnlockedAvatars();
          final selected = shop.getSelectedAnimals();

          Widget avatarDropdown(int playerIdx, Color accent) {
            return DropdownButton<String>(
              value: unlocked.contains(selected[playerIdx])
                  ? selected[playerIdx]
                  : unlocked.first,
              dropdownColor: const Color(0xFF1B2731),
              underline: const SizedBox.shrink(),
              items: unlocked.map((animal) {
                return DropdownMenuItem(
                  value: animal,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Image.asset(
                        shop.getIconImagePath(animal),
                        width: 24,
                        height: 24,
                        errorBuilder: (_, __, ___) =>
                            const Icon(Icons.pets, size: 20),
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
            );
          }

          return AlertDialog(
            backgroundColor: const Color(0xFF243442),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
            ),
            title: const Row(
              children: [
                Icon(Icons.people, color: Colors.amberAccent),
                SizedBox(width: 10),
                Text(
                  "Local Pass & Play",
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: p1Ctrl,
                          maxLength: 14,
                          style: const TextStyle(color: Colors.white),
                          decoration: const InputDecoration(
                            labelText: "Player 1 Name",
                            labelStyle: TextStyle(color: Colors.cyanAccent),
                            counterText: "",
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      avatarDropdown(0, Colors.cyanAccent),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: p2Ctrl,
                          maxLength: 14,
                          style: const TextStyle(color: Colors.white),
                          decoration: const InputDecoration(
                            labelText: "Player 2 Name",
                            labelStyle: TextStyle(color: Colors.orangeAccent),
                            counterText: "",
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      avatarDropdown(1, Colors.orangeAccent),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: ChoiceChip(
                          label: const Center(child: Text("Standard (4)")),
                          selected: targetScore == 4,
                          selectedColor: const Color(0xFF56AFC1),
                          labelStyle: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                          ),
                          onSelected: (_) =>
                              setDialogState(() => targetScore = 4),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: ChoiceChip(
                          label: const Center(child: Text("Blitz (3)")),
                          selected: targetScore == 3,
                          selectedColor: Colors.orangeAccent,
                          labelStyle: TextStyle(
                            color: targetScore == 3 ? Colors.black : Colors.white,
                            fontWeight: FontWeight.bold,
                          ),
                          onSelected: (_) =>
                              setDialogState(() => targetScore = 3),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    activeColor: Colors.cyanAccent,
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
