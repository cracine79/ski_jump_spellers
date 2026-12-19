import 'dart:math';

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

import '../../game/game_settings.dart';
import '../../game/skier_sheet.dart';
import '../../game/theme.dart';
import '../../logic/reaction.dart';
import '../../logic/run_stats.dart';
import 'storybook.dart';

// The counters on the game screen. Each one listens to the
// run's [RunStats] and redraws when it changes.

/// The lives: one little face of the skier per life. A lost life turns
/// grey and shrinks.
class LivesRow extends StatelessWidget {
  const LivesRow({super.key, required this.stats, this.size = 36});

  final RunStats stats;
  final double size;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: stats,
      builder: (context, _) => Semantics(
        label: '${stats.lives} lives left',
        excludeSemantics: true, // Read the label, not the drawn text.
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < stats.startingLives; i++)
              Padding(
                padding: const EdgeInsets.only(left: 4),
                child: _Life(lost: i >= stats.lives, size: size),
              ),
          ],
        ),
      ),
    );
  }
}

class _Life extends StatelessWidget {
  const _Life({required this.lost, required this.size});

  final bool lost;
  final double size;

  @override
  Widget build(BuildContext context) {
    return AnimatedScale(
      scale: lost ? 0.75 : 1,
      duration: const Duration(milliseconds: 400),
      curve: lost ? Curves.easeInBack : Curves.easeOutBack,
      child: AnimatedOpacity(
        opacity: lost ? 0.35 : 1,
        duration: const Duration(milliseconds: 400),
        child: ColorFiltered(
          // A lost life is drawn in greys.
          colorFilter: lost
              ? const ColorFilter.matrix([
                  0.33, 0.33, 0.33, 0, 0, //
                  0.33, 0.33, 0.33, 0, 0, //
                  0.33, 0.33, 0.33, 0, 0, //
                  0, 0, 0, 1, 0,
                ])
              : const ColorFilter.mode(Color(0x00000000), BlendMode.dst),
          child: SkierPortrait(size: size),
        ),
      ),
    );
  }
}

/// One of the skier's portraits from the sprite sheet: 1 neutral,
/// 2 nervous, 3 excited, 4 dizzy, 5 celebrating. Used for the lives, the
/// head on the progress bar and the reaction in the corner.
///
/// The chosen character's, or the one whose art is in [folder].
class SkierPortrait extends StatelessWidget {
  const SkierPortrait({
    super.key,
    this.portrait = 1,
    this.size = 36,
    this.folder,
  });

  final int portrait;
  final double size;
  final String? folder;

  @override
  Widget build(BuildContext context) {
    final sheet = SkierSheet.loadedFor(folder);
    if (sheet != null) return _paint(sheet);
    // Not loaded yet: an empty space of the right size until it is.
    return FutureBuilder<SkierSheet>(
      future: SkierSheet.load(folder),
      builder: (context, snapshot) => snapshot.hasData
          ? _paint(snapshot.data!)
          : SizedBox.square(dimension: size),
    );
  }

  Widget _paint(SkierSheet sheet) => CustomPaint(
    size: Size.square(size),
    painter: _PortraitPainter(sheet, sheet.frame('portraits_$portrait')),
  );
}

class _PortraitPainter extends CustomPainter {
  _PortraitPainter(this.sheet, this.frame);

  final SkierSheet sheet;
  final SkierFrame frame;

  @override
  void paint(Canvas canvas, Size size) {
    // The portrait's square canvas, shrunk to fit.
    final scale = size.width / frame.canvasSize.width;
    final destination = Rect.fromLTWH(
      frame.offset.dx * scale,
      frame.offset.dy * scale,
      frame.source.width * scale,
      frame.source.height * scale,
    );
    canvas.drawImageRect(
      sheet.image,
      frame.source,
      destination,
      Paint()..filterQuality = FilterQuality.medium,
    );
  }

  @override
  bool shouldRepaint(covariant _PortraitPainter old) => old.frame != frame;
}

/// The skier's face in the corner, reacting to the game: nervous as the
/// jumps come, excited after a right answer, dizzy after a crash,
/// celebrating on a big streak and at the finish. Pops when it changes.
class ReactionPortrait extends StatelessWidget {
  const ReactionPortrait({super.key, required this.reaction, this.size = 64});

  final Reaction reaction;
  final double size;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: reaction,
      builder: (context, _) {
        final mood = reaction.mood;
        return Semantics(
          label: 'Skier looks ${mood.name}',
          excludeSemantics: true,
          child: Container(
            width: size,
            height: size,
            // Round, with a soft snowy ring and a gentle shadow.
            decoration: BoxDecoration(
              color: Palette.skyLight,
              shape: BoxShape.circle,
              border: Border.all(color: Palette.snowHighlight, width: 4),
              boxShadow: [
                BoxShadow(
                  color: Palette.ink.withValues(alpha: 0.35),
                  blurRadius: 8,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: ClipOval(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 350),
                transitionBuilder: (child, animation) => ScaleTransition(
                  scale: CurvedAnimation(
                    parent: animation,
                    curve: Curves.elasticOut,
                  ),
                  child: child,
                ),
                child: SkierPortrait(
                  key: ValueKey(mood),
                  portrait: mood.portrait,
                  size: size,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// One sticker-style pill for the top right: the run's snowflakes on the
/// left, the score on the right. Both count up when they change, and the
/// snowflakes bounce each time one arrives.
class ScorePill extends StatelessWidget {
  const ScorePill({super.key, required this.stats, this.onSnowflakeSpot});

  final RunStats stats;

  /// Told where the snowflake icon is on screen, so the game can fly
  /// collected snowflakes into it.
  final ValueChanged<Rect>? onSnowflakeSpot;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: stats,
      builder: (context, _) => _StickerPill(
        padding: const EdgeInsets.fromLTRB(8, 2, 16, 2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Snowflakes: an icon and how many.
            Semantics(
              label: '${stats.snowflakes} snowflakes',
              excludeSemantics: true, // Read the label, not the drawn text.
              child: _BounceOnIncrease(
                value: stats.snowflakes,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    LayoutReporter(
                      onRect: onSnowflakeSpot,
                      child: const Icon(
                        Icons.ac_unit_rounded,
                        size: 24,
                        color: Palette.sky,
                      ),
                    ),
                    const SizedBox(width: 2),
                    _CountUp(
                      value: stats.snowflakes,
                      fill: Palette.snowHighlight,
                      fontSize: 22,
                    ),
                  ],
                ),
              ),
            ),
            // A little divider between the two.
            Container(
              width: 3,
              height: 22,
              margin: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                color: Palette.snowShade,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Semantics(
              label: 'Score ${stats.totalScore}',
              excludeSemantics: true,
              child: _CountUp(
                value: stats.totalScore,
                fill: Palette.yellow,
                fontSize: 26,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Gives [child] a quick bounce whenever [value] goes up.
class _BounceOnIncrease extends StatefulWidget {
  const _BounceOnIncrease({required this.value, required this.child});

  final int value;
  final Widget child;

  @override
  State<_BounceOnIncrease> createState() => _BounceOnIncreaseState();
}

class _BounceOnIncreaseState extends State<_BounceOnIncrease>
    with SingleTickerProviderStateMixin {
  late final AnimationController _bounce = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 260),
  );

  @override
  void didUpdateWidget(_BounceOnIncrease old) {
    super.didUpdateWidget(old);
    if (widget.value > old.value) _bounce.forward(from: 0);
  }

  @override
  void dispose() {
    _bounce.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _bounce,
      // Up to 30% bigger and back: sin goes 0 → 1 → 0.
      builder: (context, child) => Transform.scale(
        scale: 1 + 0.3 * sin(_bounce.value * pi),
        child: child,
      ),
      child: widget.child,
    );
  }
}

/// Tells [onRect] where its child is on screen, each time it's drawn.
/// The game uses this to know where the HUD ends and where the
/// snowflake counter is.
class LayoutReporter extends SingleChildRenderObjectWidget {
  const LayoutReporter({super.key, required this.onRect, super.child});

  final ValueChanged<Rect>? onRect;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      RenderLayoutReporter(onRect);

  @override
  void updateRenderObject(
    BuildContext context,
    RenderLayoutReporter renderObject,
  ) => renderObject.onRect = onRect;
}

class RenderLayoutReporter extends RenderProxyBox {
  RenderLayoutReporter(this.onRect);

  ValueChanged<Rect>? onRect;

  @override
  void paint(PaintingContext context, Offset offset) {
    super.paint(context, offset);
    onRect?.call(localToGlobal(Offset.zero) & size);
  }
}

/// A number in outlined cartoon letters that counts up to [value].
class _CountUp extends StatelessWidget {
  const _CountUp({
    required this.value,
    required this.fill,
    required this.fontSize,
  });

  final int value;
  final Color fill;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(end: value.toDouble()),
      duration: const Duration(milliseconds: 600),
      curve: Curves.easeOut,
      builder: (context, shown, _) =>
          OutlinedTitle('${shown.round()}', fill: fill, fontSize: fontSize),
    );
  }
}

/// The streak: a flame that grows hotter with each right answer in a row,
/// and a row of pips filling up toward the next super trick.
class StreakMeter extends StatelessWidget {
  const StreakMeter({super.key, required this.stats});

  final RunStats stats;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: stats,
      builder: (context, _) {
        final streak = stats.streak;
        final every = stats.superTrickStreak;
        // Pips fill up toward super tricks, and stay full while the streak
        // lasts.
        final filled = min(streak, every);
        final hot = streak > 0;
        return Semantics(
          label: 'Streak $streak',
          excludeSemantics: true, // Read the label, not the drawn text.
          child: _StickerPill(
            padding: const EdgeInsets.fromLTRB(6, 3, 12, 3),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedScale(
                  scale: hot ? 1 + min(streak, 6) * 0.06 : 0.9,
                  duration: const Duration(milliseconds: 300),
                  curve: Curves.easeOutBack,
                  child: Icon(
                    Icons.local_fire_department_rounded,
                    size: 28,
                    color: hot
                        ? Color.lerp(
                            Palette.orange,
                            Palette.red,
                            min(streak, every) / every,
                          )
                        : Palette.snowShadow,
                  ),
                ),
                OutlinedTitle(
                  '$streak',
                  fill: hot ? Palette.orange : Palette.snowHighlight,
                  fontSize: 20,
                ),
                const SizedBox(width: 6),
                for (var i = 0; i < every; i++)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 250),
                    margin: const EdgeInsets.symmetric(horizontal: 1.5),
                    width: 9,
                    height: 14,
                    decoration: BoxDecoration(
                      color: i < filled ? Palette.orange : Palette.snowShade,
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: Palette.ink, width: 2),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// How far along the course we are: a snowy track with the skier's head
/// sliding along it toward a checkered flag at the end. A little notch
/// marks each word.
class CourseProgressBar extends StatelessWidget {
  const CourseProgressBar({
    super.key,
    required this.stats,
    this.maxWidth = 360,
    this.headSize = 30,
  });

  final RunStats stats;
  final double maxWidth;
  final double headSize;

  static const double _flagWidth = 26, _trackHeight = 14;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: stats,
      builder: (context, _) => Semantics(
        label: '${stats.wordsTried} of ${stats.courseLength} words done',
        excludeSemantics: true,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth),
          child: SizedBox(
            height: headSize + 6,
            child: LayoutBuilder(builder: _bar),
          ),
        ),
      ),
    );
  }

  Widget _bar(BuildContext context, BoxConstraints constraints) {
    // The track runs from the middle of the head (at the start) to the
    // foot of the flag.
    final left = headSize / 2;
    final width = max(0.0, constraints.maxWidth - left - _flagWidth);
    final top = (headSize - _trackHeight) / 2 + 3;
    final words = stats.courseLength;

    // Slides smoothly to the new spot when a word is answered.
    return TweenAnimationBuilder<double>(
      tween: Tween(end: stats.progress),
      duration: const Duration(milliseconds: 800),
      curve: Curves.easeInOutCubic,
      builder: (context, progress, _) => Stack(
        clipBehavior: Clip.none,
        children: [
          // The empty track.
          Positioned(
            left: left,
            top: top,
            width: width,
            height: _trackHeight,
            child: Container(
              decoration: BoxDecoration(
                color: Palette.snowShade,
                borderRadius: BorderRadius.circular(_trackHeight / 2),
                border: Border.all(color: Palette.ink, width: 3),
              ),
            ),
          ),
          // The part already skied.
          Positioned(
            left: left,
            top: top,
            width: _trackHeight + (width - _trackHeight) * progress,
            height: _trackHeight,
            child: Container(
              decoration: BoxDecoration(
                color: Palette.sky,
                borderRadius: BorderRadius.circular(_trackHeight / 2),
                border: Border.all(color: Palette.ink, width: 3),
              ),
            ),
          ),
          // A notch for each word (skipped on very long courses).
          if (words <= 25)
            for (var i = 1; i < words; i++)
              Positioned(
                left: left + width * i / words - 1.5,
                top: top + 4,
                width: 3,
                height: _trackHeight - 8,
                child: const DecoratedBox(
                  decoration: BoxDecoration(color: Palette.inkSoft),
                ),
              ),
          // The checkered flag at the end.
          Positioned(
            left: left + width - 2,
            top: 0,
            width: _flagWidth,
            height: headSize + 6,
            child: const CustomPaint(painter: _FlagPainter()),
          ),
          // The skier's head, sliding along.
          Positioned(
            left: left + width * progress - headSize / 2,
            top: 0,
            child: SkierPortrait(size: headSize),
          ),
        ],
      ),
    );
  }
}

/// A little checkered flag on a pole, for the end of the progress bar.
class _FlagPainter extends CustomPainter {
  const _FlagPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final ink = Paint()
      ..color = Palette.ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    const poleX = 4.0;
    canvas.drawLine(
      Offset(poleX, size.height - 2),
      const Offset(poleX, 2),
      ink,
    );

    // 3 × 2 squares, black and white.
    final flag = Rect.fromLTWH(poleX, 3, size.width - poleX - 2, 14);
    final w = flag.width / 3, h = flag.height / 2;
    for (var row = 0; row < 2; row++) {
      for (var col = 0; col < 3; col++) {
        canvas.drawRect(
          Rect.fromLTWH(flag.left + col * w, flag.top + row * h, w, h),
          Paint()
            ..color = (row + col).isEven ? Palette.ink : Palette.snowHighlight,
        );
      }
    }
    canvas.drawRRect(
      RRect.fromRectAndRadius(flag, const Radius.circular(2)),
      ink,
    );
    // A golden knob on top of the pole.
    canvas.drawCircle(
      const Offset(poleX, 2.5),
      3,
      Paint()..color = Palette.yellow,
    );
    canvas.drawCircle(const Offset(poleX, 2.5), 3, ink);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _StickerPill extends StatelessWidget {
  const _StickerPill({
    required this.child,
    this.padding = const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
  });

  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: Palette.snowHighlight,
        borderRadius: BorderRadius.circular(30),
        border: Border.all(color: Palette.ink, width: 3),
        boxShadow: const [BoxShadow(color: Palette.ink, offset: Offset(0, 4))],
      ),
      child: child,
    );
  }
}

/// A little speedometer dial: a rainbow arc from slow (blue) to fast
/// (red), a needle, and the speed in mph underneath.
class Speedometer extends StatelessWidget {
  const Speedometer({
    super.key,
    required this.mph,
    this.size = 64,
    this.maxMph = GameSettings.speedometerMax,
  });

  /// The speed to show, in mph.
  final ValueListenable<double> mph;
  final double size;

  /// The top of the dial.
  final double maxMph;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<double>(
      valueListenable: mph,
      builder: (context, value, _) => Semantics(
        label: '${value.round()} miles per hour',
        excludeSemantics: true,
        child: Container(
          width: size * 1.25,
          height: size,
          decoration: BoxDecoration(
            color: Palette.snowHighlight,
            borderRadius: BorderRadius.circular(size * 0.3),
            border: Border.all(color: Palette.ink, width: 3),
            boxShadow: const [
              BoxShadow(color: Palette.ink, offset: Offset(0, 3)),
            ],
          ),
          child: CustomPaint(
            painter: _DialPainter((value / maxMph).clamp(0.0, 1.0)),
            child: Align(
              alignment: const Alignment(0, 0.95),
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: '${value.round()}',
                      style: TextStyle(
                        fontSize: size * 0.3,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    TextSpan(
                      text: ' mph',
                      style: TextStyle(
                        fontSize: size * 0.16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
                style: const TextStyle(color: Palette.ink, height: 1),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DialPainter extends CustomPainter {
  _DialPainter(this.fraction);

  /// How far round the dial the needle points, 0 to 1.
  final double fraction;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height * 0.56);
    final r = size.height * 0.38;
    final rect = Rect.fromCircle(center: center, radius: r);
    const start = pi * 1.1, sweep = pi * 0.8;

    // The arc: blue for slow, through yellow, to red for fast.
    canvas.drawArc(
      rect,
      start,
      sweep,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.28
        ..strokeCap = StrokeCap.round
        ..shader = const SweepGradient(
          startAngle: pi * 1.1,
          endAngle: pi * 1.9,
          colors: [Palette.sky, Palette.pineLight, Palette.yellow, Palette.red],
        ).createShader(rect),
    );

    // The needle.
    final a = start + sweep * fraction;
    final tip = center + Offset(cos(a), sin(a)) * r * 0.95;
    canvas.drawLine(
      center,
      tip,
      Paint()
        ..color = Palette.ink
        ..strokeWidth = r * 0.14
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawCircle(center, r * 0.14, Paint()..color = Palette.ink);
  }

  @override
  bool shouldRepaint(covariant _DialPainter old) => old.fraction != fraction;
}
