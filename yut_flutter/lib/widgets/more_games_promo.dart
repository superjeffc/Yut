import 'package:flutter/material.dart';
import '../utils/web_interop.dart';

const String kWordFrogUrl = 'https://wordfrog.superjeffc.com';
const String kWordFrogIconAsset = 'assets/images/word_frog_icon.png';

const String kCatCrewUrl = 'https://catcrew.superjeffc.com';
const String kCatCrewIconAsset = 'assets/images/cat_crew_icon.png';

class GamePromoCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final String url;
  final String iconAsset;
  final String semanticsLabel;
  final List<Color> gradientColors;
  final Color borderColor;
  final Color accentColor;
  final Color splashColor;
  final Color hoverColor;
  final Color trailingBackgroundColor;
  final Color iconBackgroundColor;
  final Color iconBorderColor;
  final EdgeInsetsGeometry iconPadding;
  final IconData fallbackIcon;
  final VoidCallback? onTap;

  const GamePromoCard({
    super.key,
    required this.title,
    required this.subtitle,
    required this.url,
    required this.iconAsset,
    required this.semanticsLabel,
    required this.gradientColors,
    required this.borderColor,
    required this.accentColor,
    required this.splashColor,
    required this.hoverColor,
    required this.trailingBackgroundColor,
    required this.iconBackgroundColor,
    required this.iconBorderColor,
    this.iconPadding = const EdgeInsets.all(4),
    this.fallbackIcon = Icons.extension_rounded,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      link: true,
      label: semanticsLabel,
      child: Tooltip(
        message: url,
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(14),
          clipBehavior: Clip.antiAlias,
          child: Ink(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: gradientColors,
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: borderColor,
                width: 1.2,
              ),
            ),
            child: InkWell(
              onTap: onTap ?? () => openExternalUrl(url),
              borderRadius: BorderRadius.circular(14),
              splashColor: splashColor,
              hoverColor: hoverColor,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 9,
                ),
                child: Row(
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      padding: iconPadding,
                      decoration: BoxDecoration(
                        color: iconBackgroundColor,
                        borderRadius: BorderRadius.circular(11),
                        border: Border.all(color: iconBorderColor),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(9),
                        child: Image.asset(
                          iconAsset,
                          fit: BoxFit.contain,
                          errorBuilder: (_, _, _) => Icon(
                            fallbackIcon,
                            color: accentColor,
                            size: 24,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            title,
                            style: const TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                              height: 1.15,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            subtitle,
                            style: TextStyle(
                              fontSize: 11.5,
                              color: Colors.white.withValues(alpha: 0.8),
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
                        color: trailingBackgroundColor,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.open_in_new_rounded,
                        color: accentColor,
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

class WordFrogPromoCard extends StatelessWidget {
  final VoidCallback? onTap;

  const WordFrogPromoCard({super.key, this.onTap});

  @override
  Widget build(BuildContext context) {
    return GamePromoCard(
      title: 'Play Word Frog',
      subtitle: 'Daily word-guessing puzzle',
      url: kWordFrogUrl,
      iconAsset: kWordFrogIconAsset,
      semanticsLabel: 'Play Word Frog, another game by Jeff',
      gradientColors: const [Color(0xFF1F4D36), Color(0xFF183A33)],
      borderColor: const Color(0xFF66BB6A).withValues(alpha: 0.48),
      accentColor: const Color(0xFF86EFAC),
      splashColor: const Color(0xFF86EFAC).withValues(alpha: 0.18),
      hoverColor: const Color(0xFF66BB6A).withValues(alpha: 0.14),
      trailingBackgroundColor: const Color(0xFF66BB6A).withValues(alpha: 0.2),
      iconBackgroundColor: const Color(0xFF0D1A11).withValues(alpha: 0.45),
      iconBorderColor: const Color(0xFF86EFAC).withValues(alpha: 0.3),
      iconPadding: const EdgeInsets.all(4),
      fallbackIcon: Icons.extension_rounded,
      onTap: onTap,
    );
  }
}

class CatCrewPromoCard extends StatelessWidget {
  final VoidCallback? onTap;

  const CatCrewPromoCard({super.key, this.onTap});

  @override
  Widget build(BuildContext context) {
    return GamePromoCard(
      title: 'Play Cat Crew',
      subtitle: 'Solo & co-op cat platformer',
      url: kCatCrewUrl,
      iconAsset: kCatCrewIconAsset,
      semanticsLabel: 'Play Cat Crew, another game by Jeff',
      gradientColors: const [Color(0xFF532B2E), Color(0xFF3E222B)],
      borderColor: const Color(0xFFFF6B57).withValues(alpha: 0.52),
      accentColor: const Color(0xFFFFAB9B),
      splashColor: const Color(0xFFFF9E8F).withValues(alpha: 0.18),
      hoverColor: const Color(0xFFFF6B57).withValues(alpha: 0.14),
      trailingBackgroundColor: const Color(0xFFFF6B57).withValues(alpha: 0.22),
      iconBackgroundColor: const Color(0xFFFFF7E6),
      iconBorderColor: const Color(0xFFFFAB9B).withValues(alpha: 0.48),
      iconPadding: EdgeInsets.zero,
      fallbackIcon: Icons.sports_esports_rounded,
      onTap: onTap,
    );
  }
}

class MoreGamesPromoSection extends StatelessWidget {
  final VoidCallback? onWordFrogTap;
  final VoidCallback? onCatCrewTap;

  const MoreGamesPromoSection({
    super.key,
    this.onWordFrogTap,
    this.onCatCrewTap,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'MORE GAMES BY JEFF',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w800,
            letterSpacing: 1.0,
            color: Colors.white.withValues(alpha: 0.62),
          ),
        ),
        const SizedBox(height: 10),
        WordFrogPromoCard(onTap: onWordFrogTap),
        const SizedBox(height: 8),
        CatCrewPromoCard(onTap: onCatCrewTap),
      ],
    );
  }
}
