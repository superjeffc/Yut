import 'package:flutter/material.dart';

class YutEmote {
  final String id;
  final String emoji;
  final String label;
  const YutEmote(this.id, this.emoji, this.label);
}

const List<YutEmote> kYutEmotes = [
  YutEmote("nice_roll", "🔥", "Nice roll!"),
  YutEmote("nooo", "😱", "Nooo!"),
  YutEmote("lucky", "🍀", "So lucky!"),
  YutEmote("lets_go", "🚀", "Let's go!"),
  YutEmote("oops", "😅", "Oops!"),
  YutEmote("gg", "🤝", "GG!"),
];

YutEmote? findEmote(String? id) {
  if (id == null) return null;
  for (final e in kYutEmotes) {
    if (e.id == id) return e;
  }
  return null;
}

class EmoteBubble extends StatelessWidget {
  final String emoteId;
  final bool alignRight;

  const EmoteBubble({
    super.key,
    required this.emoteId,
    this.alignRight = false,
  });

  @override
  Widget build(BuildContext context) {
    final emote = findEmote(emoteId);
    if (emote == null) return const SizedBox.shrink();

    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.7, end: 1.0),
      duration: const Duration(milliseconds: 220),
      curve: Curves.elasticOut,
      builder: (_, scale, child) => Transform.scale(scale: scale, child: child),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: const Color(0xFF1F2B34).withValues(alpha: 0.95),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: Colors.amberAccent.withValues(alpha: 0.8), width: 1.5),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.35),
              blurRadius: 8,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(emote.emoji, style: const TextStyle(fontSize: 16)),
            const SizedBox(width: 6),
            Text(
              emote.label,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

void showEmotePickerSheet(
  BuildContext context, {
  required void Function(String emoteId) onSelect,
}) {
  showModalBottomSheet(
    context: context,
    backgroundColor: const Color(0xFF23313D),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (ctx) {
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                "Send Quick Reaction",
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                alignment: WrapAlignment.center,
                children: kYutEmotes.map((e) {
                  return ActionChip(
                    backgroundColor: const Color(0xFF34495E),
                    side: BorderSide(color: Colors.cyan.withValues(alpha: 0.4)),
                    avatar: Text(e.emoji, style: const TextStyle(fontSize: 16)),
                    label: Text(
                      e.label,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    onPressed: () {
                      Navigator.pop(ctx);
                      onSelect(e.id);
                    },
                  );
                }).toList(),
              ),
            ],
          ),
        ),
      );
    },
  );
}
