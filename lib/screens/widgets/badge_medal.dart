import 'package:material_ui/material_ui.dart';

import '../../game/theme.dart';
import '../../logic/badges.dart';

/// A round, glossy badge: a bronze, silver or gold ring round its icon.
///
/// Not earned yet ([level] 0), it's a grey shape with a little padlock,
/// so players can see what's out there to earn. A bronze-silver-gold
/// badge has three little stars under it, filled up to its level.
class BadgeMedal extends StatelessWidget {
  const BadgeMedal({
    super.key,
    required this.badge,
    required this.level,
    this.size = 84,
    this.showStars = true,
  });

  final GameBadge badge;
  final int level;
  final double size;

  /// The three level stars under a bronze-silver-gold badge.
  final bool showStars;

  bool get earned => level > 0;

  @override
  Widget build(BuildContext context) {
    final ring = TierColors.forLevel(level, badge.levels);
    final medal = SizedBox.square(
      dimension: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // The ring, with a solid shadow under it like the other cards.
          Container(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color.lerp(ring, Colors.white, 0.45)!,
                  ring,
                  Color.lerp(ring, Palette.ink, 0.25)!,
                ],
              ),
              border: Border.all(color: Palette.ink, width: size * 0.04),
              boxShadow: [
                BoxShadow(color: Palette.ink, offset: Offset(0, size * 0.05)),
              ],
            ),
          ),
          // The face, with the icon on it.
          Padding(
            padding: EdgeInsets.all(size * 0.15),
            child: Container(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: earned ? Palette.snowHighlight : const Color(0xFFDDE1EE),
                border: Border.all(color: Palette.ink, width: size * 0.03),
              ),
              child: Center(
                child: Icon(
                  badge.shownIcon(level),
                  size: size * 0.4,
                  color: earned ? badge.color : const Color(0xFF9EA4C2),
                  shadows: earned
                      ? [
                          Shadow(
                            color: Palette.ink,
                            offset: Offset(0, size * 0.025),
                          ),
                        ]
                      : null,
                ),
              ),
            ),
          ),
          // A shine across the top of the ring.
          Positioned(
            left: size * 0.22,
            top: size * 0.07,
            child: Container(
              width: size * 0.22,
              height: size * 0.07,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: earned ? 0.7 : 0.4),
                borderRadius: BorderRadius.circular(size),
              ),
            ),
          ),
          if (!earned)
            Positioned(
              right: -size * 0.02,
              bottom: -size * 0.02,
              child: Container(
                padding: EdgeInsets.all(size * 0.04),
                decoration: BoxDecoration(
                  color: Palette.snowHighlight,
                  shape: BoxShape.circle,
                  border: Border.all(color: Palette.ink, width: size * 0.03),
                ),
                child: Icon(
                  Icons.lock_rounded,
                  size: size * 0.18,
                  color: Palette.ink,
                ),
              ),
            ),
        ],
      ),
    );
    final label = earned
        ? '${badge.nameAt(level)} badge'
        : badge.hiddenAt(level)
        ? 'Secret badge, not found yet'
        : '${badge.name} badge, not earned yet';
    return Semantics(
      label: label,
      excludeSemantics: true,
      child: !showStars || !badge.tiered
          ? medal
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                medal,
                SizedBox(height: size * 0.08),
                LevelStars(level: level, size: size * 0.2),
              ],
            ),
    );
  }
}

/// Three little stars: bronze, silver, gold, filled up to [level].
class LevelStars extends StatelessWidget {
  const LevelStars({super.key, required this.level, this.size = 18});

  final int level;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 1; i <= 3; i++)
          Icon(
            Icons.star_rounded,
            size: size,
            // Not reached yet: a faint outline-grey star.
            color: i <= level
                ? TierColors.forLevel(i, 3)
                : Palette.ink.withValues(alpha: 0.15),
            shadows: i <= level
                ? const [Shadow(color: Palette.ink, offset: Offset(0, 1.5))]
                : null,
          ),
      ],
    );
  }
}
