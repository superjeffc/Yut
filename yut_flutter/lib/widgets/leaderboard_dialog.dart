import 'dart:math';
import 'package:flutter/material.dart';
import '../domain/shop.dart';
import 'animal_preview_dialog.dart';

void showLeaderboardDialog(BuildContext context) {
  showDialog(
    context: context,
    builder: (_) => const _LeaderboardDialog(),
  );
}

class _LeaderboardDialog extends StatefulWidget {
  const _LeaderboardDialog();

  @override
  State<_LeaderboardDialog> createState() => _LeaderboardDialogState();
}

class _LeaderboardDialogState extends State<_LeaderboardDialog> {
  final GlobalKey<LeaderboardViewState> _viewKey =
      GlobalKey<LeaderboardViewState>();

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final availHeight = media.size.height - media.viewInsets.bottom;
    final dialogHeight = min(430.0, max(250.0, availHeight * 0.62));
    final dialogWidth = min(media.size.width - 28, 440.0);

    return AlertDialog(
      backgroundColor: const Color(0xFF22313F),
      insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 18),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      titlePadding: const EdgeInsets.fromLTRB(16, 16, 12, 8),
      contentPadding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
      title: Row(
        children: [
          const Icon(Icons.leaderboard, color: Colors.amberAccent, size: 22),
          const SizedBox(width: 8),
          const Expanded(
            child: Text(
              "Leaderboard",
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 18,
              ),
            ),
          ),
          IconButton(
            tooltip: "Refresh",
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.refresh, color: Colors.cyanAccent, size: 20),
            onPressed: () => _viewKey.currentState?.reload(),
          ),
        ],
      ),
      content: SizedBox(
        width: dialogWidth,
        height: dialogHeight,
        child: LeaderboardView(key: _viewKey),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text("CLOSE", style: TextStyle(color: Colors.white)),
        ),
      ],
    );
  }
}

class LeaderboardView extends StatefulWidget {
  const LeaderboardView({super.key});

  @override
  State<LeaderboardView> createState() => LeaderboardViewState();
}

class LeaderboardViewState extends State<LeaderboardView> {
  final TextEditingController _firstNameCtrl = TextEditingController();
  bool _editingFirstName = false;
  String? _nameError;
  bool _loading = false;
  String? _error;
  List<Map<String, dynamic>> _entries = [];
  Map<String, dynamic>? _myEntry;
  int? _myRank;

  @override
  void initState() {
    super.initState();
    reload();
  }

  @override
  void dispose() {
    _firstNameCtrl.dispose();
    super.dispose();
  }

  Future<void> reload() async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await Shop.instance.submitLeaderboardEntry();
      final data = await Shop.instance.fetchLeaderboard();
      if (mounted) {
        setState(() {
          _entries =
              ((data["entries"] as List?) ?? []).cast<Map<String, dynamic>>();
          _myEntry = data["myEntry"] as Map<String, dynamic>?;
          _myRank = (data["myRank"] as num?)?.toInt();
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString().replaceAll("Exception:", "").trim();
          _loading = false;
        });
      }
    }
  }

  Future<void> _saveFirstName() async {
    final validationError = Shop.validateUsername(_firstNameCtrl.text);
    if (validationError != null) {
      setState(() => _nameError = validationError);
      return;
    }
    final saved = Shop.instance.setFirstName(_firstNameCtrl.text);
    _firstNameCtrl.text = saved;
    setState(() {
      _nameError = null;
      _editingFirstName = false;
    });
    await reload();
  }

  @override
  Widget build(BuildContext context) {
    final shop = Shop.instance;
    final myId = shop.getPlayerId();
    final myDisplayName = shop.getDisplayName();
    final isMeInTopList = _entries.any(
      (row) =>
          row["is_me"] == true ||
          (row["player_id"] != null && row["player_id"] == myId),
    );

    return Column(
      children: [
        Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(
            color: const Color(0xFF1A2630),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: _editingFirstName
                  ? Colors.cyanAccent.withValues(alpha: 0.65)
                  : Colors.white12,
            ),
          ),
          child: _editingFirstName
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: SizedBox(
                            height: 34,
                            child: TextField(
                              controller: _firstNameCtrl,
                              autofocus: true,
                              maxLength: 16,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                              ),
                              decoration: InputDecoration(
                                hintText: "Username",
                                hintStyle: const TextStyle(
                                  color: Colors.white38,
                                  fontSize: 12,
                                ),
                                counterText: "",
                                isDense: true,
                                filled: true,
                                fillColor: const Color(0xFF121C24),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(8),
                                  borderSide: BorderSide.none,
                                ),
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 8,
                                ),
                              ),
                              onChanged: (_) {
                                if (_nameError != null) {
                                  setState(() => _nameError = null);
                                }
                              },
                              onSubmitted: (_) => _saveFirstName(),
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        SizedBox(
                          height: 34,
                          child: ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF56AFC1),
                              foregroundColor: Colors.white,
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 10),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8),
                              ),
                            ),
                            onPressed: _saveFirstName,
                            child: const Text(
                              "SAVE",
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 11.5,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (_nameError != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 5, left: 2),
                        child: Text(
                          _nameError!,
                          style: const TextStyle(
                            color: Colors.redAccent,
                            fontSize: 11,
                          ),
                        ),
                      ),
                  ],
                )
              : Row(
                  children: [
                    const Icon(Icons.badge_outlined,
                        color: Colors.cyanAccent, size: 17),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Text(
                        "Username: $myDisplayName",
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 12.5,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: () {
                        _firstNameCtrl.text =
                            shop.hasCustomFirstName() ? myDisplayName : "";
                        setState(() {
                          _nameError = null;
                          _editingFirstName = true;
                        });
                      },
                      child: const Padding(
                        padding:
                            EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.edit,
                                color: Colors.cyanAccent, size: 14),
                            SizedBox(width: 3),
                            Text(
                              "Edit",
                              style: TextStyle(
                                color: Colors.cyanAccent,
                                fontSize: 11.5,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
        ),
        if (_myEntry != null && !isMeInTopList)
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.cyanAccent.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(12),
              border:
                  Border.all(color: Colors.cyanAccent.withValues(alpha: 0.45)),
            ),
            child: Row(
              children: [
                Text(
                  "#${_myRank ?? '-'}",
                  style: const TextStyle(
                    color: Colors.amberAccent,
                    fontWeight: FontWeight.w900,
                    fontSize: 15,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    "${_myEntry!["name"]} (You)",
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 13.5,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  "${_myEntry!["rating"]} pts",
                  style: const TextStyle(
                    color: Colors.cyanAccent,
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
        Expanded(
          child: _loading
              ? const Center(
                  child: CircularProgressIndicator(color: Colors.cyanAccent))
              : _error != null
                  ? Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            _error!,
                            style: const TextStyle(color: Colors.white70),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 8),
                          TextButton(
                            onPressed: reload,
                            child: const Text(
                              "Retry",
                              style: TextStyle(color: Colors.cyanAccent),
                            ),
                          ),
                        ],
                      ),
                    )
                  : _entries.isEmpty
                      ? const Center(
                          child: Text(
                            "Play a match to claim #1 on the leaderboard!",
                            style: TextStyle(color: Colors.white70),
                            textAlign: TextAlign.center,
                          ),
                        )
                      : ListView.builder(
                          itemCount: _entries.length,
                          itemBuilder: (ctx, i) {
                            final row = _entries[i];
                            final isMe = row["is_me"] == true ||
                                (row["player_id"] != null &&
                                    row["player_id"] == myId);
                            final avatar = (row["avatar"] ?? "Seal").toString();

                            return Container(
                              margin: const EdgeInsets.only(bottom: 6),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                color: isMe
                                    ? const Color(0xFF284255)
                                    : const Color(0xFF1A2630),
                                borderRadius: BorderRadius.circular(10),
                                border: isMe
                                    ? Border.all(
                                        color: Colors.cyanAccent
                                            .withValues(alpha: 0.45),
                                      )
                                    : null,
                              ),
                              child: Row(
                                children: [
                                  SizedBox(
                                    width: 28,
                                    child: Center(
                                      child: i < 3
                                          ? Icon(
                                              Icons.emoji_events,
                                              size: 18,
                                              color: i == 0
                                                  ? const Color(0xFFF1C40F)
                                                  : (i == 1
                                                      ? const Color(0xFFBDC3C7)
                                                      : const Color(0xFFCD7F32)),
                                            )
                                          : Text(
                                              "#${i + 1}",
                                              style: const TextStyle(
                                                color: Colors.white70,
                                                fontSize: 12,
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                    ),
                                  ),
                                  Tooltip(
                                    message: "View splash art",
                                    child: GestureDetector(
                                      onTap: () =>
                                          showAnimalSplashPreviewDialog(
                                        context,
                                        animalId: avatar,
                                        onChanged: () {
                                          if (mounted) setState(() {});
                                        },
                                      ),
                                      child: MouseRegion(
                                        cursor: SystemMouseCursors.click,
                                        child: Image.asset(
                                          Shop.instance
                                              .getIconImagePath(avatar),
                                          width: 26,
                                          height: 26,
                                          errorBuilder: (_, _, _) => const Icon(
                                            Icons.pets,
                                            color: Colors.white,
                                            size: 20,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          "${row["name"] ?? "Player"}${isMe ? " (You)" : ""}",
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            color: isMe
                                                ? Colors.cyanAccent
                                                : Colors.white,
                                            fontWeight: FontWeight.bold,
                                            fontSize: 13,
                                          ),
                                        ),
                                        Text(
                                          "Online: ${row["online_wins"] ?? 0}W • AI: ${row["ai_wins"] ?? 0}W",
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            color: Colors.white54,
                                            fontSize: 10.5,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    "${row["rating"] ?? 1000}",
                                    style: const TextStyle(
                                      color: Colors.amberAccent,
                                      fontWeight: FontWeight.w900,
                                      fontSize: 14,
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
        ),
      ],
    );
  }
}
