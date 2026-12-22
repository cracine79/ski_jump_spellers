import 'dart:io' show Platform;
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../../data/badge_art.dart';
import '../../game/theme.dart';
import '../../logic/badges.dart';

/// What a badge looks like, from its kind and level:
///  - not earned: a grey medal with a little padlock
///  - a secret not found yet: a mysterious purple medal with a "?"
///  - bronze: a medal with a ribbon hanging below
///  - silver: shinier, with a star on top
///  - gold (and every one-level badge): a glowing sunburst behind it, a
///    crown of three stars, a shine sweeping across now and then, and
///    twinkling sparkles
///  - a category of the Mountains: a stitched patch; a grade's champ: a
///    laurel wreath; Top of the World: a crown
///
/// The picture in the middle is the badge's own illustrated emblem
/// (`assets/badges/<id>.png`, see [badgeArt]) or, until it has one, its
/// icon.
///
/// A bronze-silver-gold badge has three little stars under it, filled up
/// to its level.
class BadgeMedal extends StatefulWidget {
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

  /// Whether gold badges shine and twinkle. Off in widget tests, where a
  /// never-ending animation would stop the screen from ever settling.
  static bool animate = !Platform.environment.containsKey('FLUTTER_TEST');

  @override
  State<BadgeMedal> createState() => _BadgeMedalState();
}

/// How a badge is shaped.
enum _Kind { medal, patch, champ, crown }

class _BadgeMedalState extends State<BadgeMedal>
    with SingleTickerProviderStateMixin {
  AnimationController? _shine;

  GameBadge get badge => widget.badge;
  int get level => widget.level;
  bool get earned => level > 0;
  bool get hidden => badge.hiddenAt(level);

  /// 1 = bronze, 2 = silver, 3 = gold (a one-level badge is gold).
  int get tier => !earned
      ? 0
      : badge.levels == 1
      ? 3
      : level.clamp(1, 3);

  _Kind get kind => badge.id.startsWith('category_')
      ? _Kind.patch
      : badge.id.startsWith('mountain_')
      ? _Kind.champ
      : badge.id == 'top_of_the_world'
      ? _Kind.crown
      : _Kind.medal;

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(BadgeMedal old) {
    super.didUpdateWidget(old);
    _sync();
  }

  /// Gold badges get a clock for their shine and sparkles.
  void _sync() {
    final wanted = BadgeMedal.animate && tier == 3;
    if (wanted && _shine == null) {
      _shine = AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 3200),
      )..repeat();
    } else if (!wanted && _shine != null) {
      _shine!.dispose();
      _shine = null;
    }
  }

  @override
  void dispose() {
    _shine?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = widget.size;
    final shine = _shine;
    final medal = SizedBox.square(
      dimension: size,
      child: shine == null
          ? _medal(size, 0)
          : AnimatedBuilder(
              animation: shine,
              builder: (context, _) => _medal(size, shine.value),
            ),
    );
    final label = earned
        ? '${badge.nameAt(level)} badge'
        : hidden
        ? 'Secret badge, not found yet'
        : '${badge.name} badge, not earned yet';
    final ribbon = earned && kind == _Kind.medal;
    return Semantics(
      label: label,
      excludeSemantics: true,
      child: !widget.showStars || !badge.tiered
          ? Padding(
              // Room for the ribbon tails below.
              padding: EdgeInsets.only(bottom: ribbon ? size * 0.3 : 0),
              child: medal,
            )
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                medal,
                SizedBox(height: size * (ribbon ? 0.34 : 0.08)),
                LevelStars(level: level, size: size * 0.2),
              ],
            ),
    );
  }

  /// The medal's painted frame: `assets/badges/frame_<name>.png`.
  String get frame => hidden
      ? 'secret'
      : !earned
      ? 'locked'
      : switch (kind) {
          _Kind.patch => 'patch',
          _Kind.champ => 'champ',
          _Kind.crown => 'crown',
          _Kind.medal => const ['bronze', 'silver', 'gold'][tier - 1],
        };

  /// The whole medal at [t] through its shine (0–1).
  ///
  /// A frame picture is 400x450 with its 200-wide centre circle at
  /// (200, 230), so in centre-circle widths it is 2 wide and 2.25 tall,
  /// with the circle's middle 1.15 down. The circle is [_face] of [size]
  /// across, which makes the ring about [size].
  Widget _medal(double size, double t) {
    final face = size * _face;
    final glow = tier == 3 ? 0.5 + 0.5 * sin(t * 2 * pi) : 0.0;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        // Gold: a soft sunburst behind, gently pulsing.
        if (tier == 3)
          Positioned(
            left: size / 2 - size * 0.8,
            top: size / 2 - size * 0.8,
            child: Opacity(
              opacity: 0.75 + 0.2 * glow,
              child: Transform.scale(
                scale: 0.96 + 0.08 * glow,
                child: Image.asset(
                  'assets/badges/sunburst.png',
                  width: size * 1.6,
                  height: size * 1.6,
                ),
              ),
            ),
          ),
        // The painted frame.
        Positioned(
          left: size / 2 - face,
          top: size / 2 - face * 1.15,
          child: Image.asset(
            'assets/badges/frame_$frame.png',
            width: face * 2,
            height: face * 2.25,
          ),
        ),
        // The emblem in the centre circle, with the gold shine sweeping
        // across it.
        Positioned(
          left: size / 2 - face / 2,
          top: size / 2 - face / 2,
          child: ClipOval(
            child: SizedBox.square(
              dimension: face,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Center(child: _emblem(face)),
                  if (tier == 3 && t > 0)
                    CustomPaint(painter: _SweepPainter(t)),
                ],
              ),
            ),
          ),
        ),
        // Gold: sparkles twinkling round the ring, each in turn.
        if (tier == 3 && t > 0)
          for (final (i, spot) in _sparkleSpots.indexed)
            if (sin(((t * 2 + i / _sparkleSpots.length) % 1) * pi)
                case final glint when glint > 0.05)
              Positioned(
                left: spot.dx * size - size * 0.15 * glint,
                top: spot.dy * size - size * 0.15 * glint,
                child: Image.asset(
                  'assets/badges/sparkle.png',
                  width: size * 0.3 * glint,
                  height: size * 0.3 * glint,
                ),
              ),
        if (!earned && !hidden)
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
    );
  }

  /// How wide the centre circle is, out of the medal's size.
  static const _face = 0.72;

  /// Where gold sparkles twinkle, as fractions of the medal's size.
  static const _sparkleSpots = [
    Offset(0.9, 0.12),
    Offset(0.06, 0.4),
    Offset(0.94, 0.72),
    Offset(0.14, 0.88),
  ];

  /// The picture in the middle: the illustrated emblem (in colour once
  /// earned, a grey silhouette before), or the icon.
  Widget _emblem(double size) {
    if (!hidden && badgeArt.contains(badge.id)) {
      final picture = Image.asset(
        'assets/badges/${badge.id}.png',
        width: size * 0.86,
        height: size * 0.86,
        fit: BoxFit.contain,
      );
      return earned
          ? picture
          : Opacity(
              opacity: 0.45,
              child: ColorFiltered(
                colorFilter: const ColorFilter.matrix([
                  0.33, 0.33, 0.33, 0, 0, //
                  0.33, 0.33, 0.33, 0, 0,
                  0.33, 0.33, 0.33, 0, 0,
                  0, 0, 0, 1, 0,
                ]),
                child: picture,
              ),
            );
    }
    return Icon(
      badge.shownIcon(level),
      size: size * 0.55,
      color: hidden
          ? const Color(0xFF7A5BC7)
          : earned
          ? badge.color
          : const Color(0xFF9EA4C2),
      shadows: earned
          ? [Shadow(color: Palette.ink, offset: Offset(0, size * 0.025))]
          : null,
    );
  }
}

/// A band of light sweeping across the face, once each turn of the clock.
class _SweepPainter extends CustomPainter {
  _SweepPainter(this.t);

  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    // Sweeps in the first third, then rests.
    final p = t / 0.35;
    if (p >= 1) return;
    final x = -size.width * 0.6 + p * size.width * 2.2;
    final band = Path()
      ..moveTo(x, 0)
      ..lineTo(x + size.width * 0.22, 0)
      ..lineTo(x - size.width * 0.18, size.height)
      ..lineTo(x - size.width * 0.4, size.height)
      ..close();
    canvas.drawPath(
      band,
      Paint()..color = Colors.white.withValues(alpha: 0.55),
    );
  }

  @override
  bool shouldRepaint(_SweepPainter old) => old.t != t;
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
