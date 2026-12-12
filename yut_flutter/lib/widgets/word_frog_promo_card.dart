import 'package:flutter/material.dart';
import '../utils/web_interop.dart';

const String kWordFrogUrl = 'https://wordfrog.superjeffc.com';
const String kWordFrogIconAsset = 'assets/images/word_frog_icon.png';

class WordFrogPromoCard extends StatelessWidget {
  final VoidCallback? onTap;

  const WordFrogPromoCard({super.key, this.onTap});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      link: true,
      label: 'Play Word Frog, another game by Jeff',
      child: Tooltip(
        message: kWordFrogUrl,
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(14),
          clipBehavior: Clip.antiAlias,
          child: Ink(
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF1F4D36), Color(0xFF183A33)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: const Color(0xFF66BB6A).withValues(alpha: 0.48),
                width: 1.2,
              ),
            ),
            child: InkWell(
              onTap: onTap ?? () => openExternalUrl(kWordFrogUrl),
              borderRadius: BorderRadius.circular(14),
              splashColor: const Color(0xFF86EFAC).withValues(alpha: 0.18),
              hoverColor: const Color(0xFF66BB6A).withValues(alpha: 0.14),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                child: Row(
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: const Color(0xFF0D1A11).withValues(alpha: 0.45),
                        borderRadius: BorderRadius.circular(11),
                        border: Border.all(
                          color: const Color(0xFF86EFAC).withValues(alpha: 0.3),
                        ),
                      ),
                      child: Image.asset(
                        kWordFrogIconAsset,
                        fit: BoxFit.contain,
                        errorBuilder: (_, _, _) => const Icon(
                          Icons.extension_rounded,
                          color: Color(0xFF86EFAC),
                          size: 24,
                        ),
                      ),
                    ),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text(
                            "ANOTHER GAME BY JEFF",
                            style: TextStyle(
                              fontSize: 9.5,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.8,
                              color: Color(0xFF86EFAC),
                            ),
                          ),
                          const SizedBox(height: 2),
                          const Text(
                            "Play Word Frog",
                            style: TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                              height: 1.15,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            "Daily word-guessing puzzle",
                            style: TextStyle(
                              fontSize: 11.5,
                              color: Colors.white.withValues(alpha: 0.78),
                              height: 1.2,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(
                        color: const Color(0xFF66BB6A).withValues(alpha: 0.2),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.open_in_new_rounded,
                        color: Color(0xFF86EFAC),
                        size: 16,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
