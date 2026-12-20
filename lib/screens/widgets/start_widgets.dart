import 'dart:math';

import 'package:flutter/scheduler.dart' show Ticker;
import 'package:material_ui/material_ui.dart';

import '../../data/characters.dart';
import '../../game/theme.dart';
import 'snowball_prank.dart' show SnowballThrow;

// The moving parts of the start screen: the logo, falling snow, the
// waving skier, the snow's tracks and sparkles, and a "pulse" for the
// Play button.
//
// Each one takes `animate`. Tests turn it off: a widget test waits for
// every animation to finish, and these never finish.

/// A clock for widgets that animate forever: [build] gets the seconds
/// since the widget appeared, every frame. (A Ticker calls us back once
/// per screen refresh.)
class _Clock extends StatefulWidget {
  const _Clock({required this.animate, required this.builder});

  final bool animate;
  final Widget Function(BuildContext context, double seconds) builder;

  @override
  State<_Clock> createState() => _ClockState();
}

class _ClockState extends State<_Clock> with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(
    (elapsed) => setState(() => _seconds = elapsed.inMicroseconds / 1e6),
  );
  // Still pictures (tests) show the moment everything has popped in.
  double _seconds = 10;

  @override
  void initState() {
    super.initState();
    if (widget.animate) {
      _seconds = 0;
      _ticker.start();
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _seconds);
}

// ---------------------------------------------------------------------
// The logo.

/// The "Ski Jump Spellers" logo. It drops in with one small bounce when
/// the screen appears, then floats very gently.
class LogoTitle extends StatelessWidget {
  const LogoTitle({super.key, required this.width, this.animate = true});

  final double width;
  final bool animate;

  static const asset = 'assets/Homepage/title/logo.png';

  /// The float: this many pixels up and down, once every [_floatTime]
  /// seconds.
  static const _float = 2.0;
  static const _floatTime = 4.0;

  @override
  Widget build(BuildContext context) {
    // The picture is made once; only its position changes.
    final logo = Image.asset(
      asset,
      width: width,
      semanticLabel: 'Ski Jump Spellers',
      filterQuality: FilterQuality.medium,
    );
    return _Clock(
      animate: animate,
      builder: (context, t) {
        // Drop in from a little above and settle with one bounce.
        final drop = (t / 0.8).clamp(0.0, 1.0);
        final fall = (1 - Curves.bounceOut.transform(drop)) * -width * 0.12;
        final float = sin(t * 2 * pi / _floatTime) * _float;
        return Opacity(
          opacity: (t / 0.15).clamp(0.0, 1.0),
          child: Transform.translate(
            offset: Offset(0, fall + float),
            child: logo,
          ),
        );
      },
    );
  }
}

// ---------------------------------------------------------------------
// Falling snow.

/// Snowflakes drifting down the whole screen. Use two: a [far] layer
/// behind everything (small, slow, faint) and a near one in front
/// (bigger, faster), for depth.
class Snowfall extends StatelessWidget {
  const Snowfall({super.key, this.far = false, this.animate = true});

  final bool far;
  final bool animate;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: _Clock(
        animate: animate,
        builder: (context, t) => CustomPaint(
          size: Size.infinite,
          painter: _SnowPainter(t, far: far),
        ),
      ),
    );
  }
}

class _SnowPainter extends CustomPainter {
  _SnowPainter(this.t, {required this.far});

  final double t;
  final bool far;

  @override
  void paint(Canvas canvas, Size size) {
    // The same flakes every frame (fixed seed); only time moves them.
    final random = Random(far ? 7 : 11);
    final count = far ? 34 : 12;
    final paint = Paint()
      ..color = Palette.snowHighlight.withValues(alpha: far ? 0.5 : 0.85);
    for (var i = 0; i < count; i++) {
      final radius = far
          ? 1.2 + random.nextDouble() * 1.6
          : 2.5 + random.nextDouble() * 2.5;
      final speed = (far ? 10 : 24) + random.nextDouble() * (far ? 8 : 16);
      final startY = random.nextDouble();
      final x0 = random.nextDouble();
      final swayPhase = random.nextDouble() * 2 * pi;
      final travel = size.height + 20;
      final y = (startY * travel + t * speed) % travel - 10;
      final x = x0 * size.width + sin(t * 0.5 + swayPhase) * (far ? 6 : 12);
      canvas.drawCircle(Offset(x, y), radius, paint);
    }
  }

  @override
  bool shouldRepaint(_SnowPainter old) => old.t != t;
}

// ---------------------------------------------------------------------
// The skier.

/// The chosen [character] standing on the hill, waving: frames 1, 2, 1, 2 (0.3 s
/// each), then a 2 second pause, over and over. Also bobs gently up and
/// down.
///
/// Draws them [height] tall, standing on the hill top, which (in the
/// middle) is [belowCrest] pixels above the widget's bottom edge (so there's room
/// to draw the snow drift below it). The skis sink a few pixels into the
/// snow, with a little drift in front hiding their bottom edge.
class IdleSkier extends StatefulWidget {
  const IdleSkier({
    super.key,
    required this.height,
    required this.belowCrest,
    required this.hillDrop,
    required this.character,
    this.animate = true,
  });

  /// Who's waving: their [SkiCharacter.waveFrames] are shown.
  final SkiCharacter character;
  final double height;
  final double belowCrest;

  /// How much lower the hill top is a given distance from the middle
  /// (the hill is a dome).
  final double Function(double dx) hillDrop;
  final bool animate;

  /// Each wave frame shows this long, in seconds.
  static const waveStep = 0.3;

  /// Waves 1-2-1-2, then rests on frame 1 for this long.
  static const pause = 2.0;

  /// The snowball-throwing pictures are bigger than the waving ones, by
  /// this much of the waving picture's width on each side and of its
  /// height on top (a throwing arm reaches further). Must match PAD_SIDE
  /// and PAD_TOP in tools/build_snowball_art.py.
  static const snowballPadSide = 0.25;
  static const snowballPadTop = 0.12;

  /// The bob: this many pixels up and down, once every [bobTime] seconds.
  static const bob = 3.5;
  static const bobTime = 2.0;

  /// How far the bottom of the picture is below the hill top at the
  /// highest point of the bob, as a fraction of the skier's height (it's
  /// lower by [bob] at the lowest). The skis are drawn at a slant, so
  /// the skier stands a little down the near side of the hill, with the
  /// middle of the skis on the snow; banks of snow hide the front tip
  /// and the back of the other ski (see [_DriftPainter]).
  static const sink = 0.085;

  /// Where the bottoms of the skis are across the picture: 0 = its left
  /// edge, 1 = its right edge. (Measured: the pose leans, so the skis are
  /// right of the middle.)
  static const skiCenter = 0.6;

  /// The underside of the skis, measured on the pictures (both frames;
  /// Zack's, Ruby's, Penny's and Benny's are within about a percent of
  /// each other):
  /// how far across (0 = left edge) and how far down (1 = bottom edge).
  static const skiUnderside = [
    (0.22, 0.885),
    (0.25, 0.894),
    (0.3, 0.908),
    (0.35, 0.922),
    (0.4, 0.936),
    (0.45, 0.951),
    (0.5, 0.965),
    (0.55, 0.979),
    (0.6, 0.99),
    (0.65, 0.997),
    (0.7, 0.996),
    (0.75, 0.982),
    (0.78, 0.945),
    (0.8, 0.945),
    (0.85, 0.953),
    (0.9, 0.956),
    (0.95, 0.951),
    (0.98, 0.945),
  ];

  /// The highest the skis' underside reaches between [from] and [to]
  /// across the picture (as a fraction down it), or null if no ski is
  /// there.
  static double? skiTopBetween(double from, double to) {
    double? top;
    for (final (x, y) in skiUnderside) {
      if (x < from || x > to) continue;
      if (top == null || y < top) top = y;
    }
    return top;
  }

  /// Which frame (0 or 1) to show [t] seconds after the screen appeared.
  static int frameAt(double t) {
    const waving = waveStep * 4;
    final inCycle = t % (waving + pause);
    if (inCycle >= waving) return 0; // Resting.
    return (inCycle / waveStep).floor() % 2;
  }

  @override
  State<IdleSkier> createState() => _IdleSkierState();
}

class _IdleSkierState extends State<IdleSkier> {
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Load everyone's pictures now, so the first swap (or a change of
    // character) doesn't flash.
    for (final c in characters) {
      for (final frame in [...c.waveFrames, ...c.snowballFrames]) {
        precacheImage(AssetImage(frame), context);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final height = widget.height;
    final width = height * widget.character.waveAspect;
    final below = widget.belowCrest;
    return Semantics(
      label: '${widget.character.name} the skier, waving',
      child: _Clock(
        animate: widget.animate,
        builder: (context, t) {
          // 0 at the bottom of the bob, 1 at the top.
          final up = (1 - cos(t * 2 * pi / IdleSkier.bobTime)) / 2;
          final skiX = (IdleSkier.skiCenter - 0.5) * width;
          final sink = height * IdleSkier.sink + (1 - up) * IdleSkier.bob;
          return Stack(
            alignment: Alignment.bottomCenter,
            clipBehavior: Clip.none,
            children: [
              // Soft shadow on the snow, a touch smaller as they rise.
              Positioned.fill(
                child: CustomPaint(
                  painter: _ShadowPainter(
                    // Under the middle of the skis.
                    crestFromBottom:
                        below -
                        height * IdleSkier.sink -
                        widget.hillDrop(skiX) * 0.3,
                    centerX: skiX,
                    width: width * 0.8 * (1 - up * 0.05),
                  ),
                ),
              ),
              Positioned(
                bottom: below - sink,
                child: switch (SnowballThrow.frameAt(
                  SnowballThrow.time.value,
                )) {
                  // Throwing a snowball (see snowball_prank.dart).
                  final n? when widget.character.snowballFrames.isNotEmpty =>
                    Image.asset(
                      widget.character.snowballFrames[n],
                      height: height * (1 + IdleSkier.snowballPadTop),
                      width: width * (1 + 2 * IdleSkier.snowballPadSide),
                      gaplessPlayback: true,
                      filterQuality: FilterQuality.medium,
                      excludeFromSemantics: true,
                    ),
                  _ => Image.asset(
                    widget.character.waveFrames[IdleSkier.frameAt(t)],
                    height: height,
                    width: width,
                    // Keep showing the old frame until the new one is
                    // ready, rather than flashing empty.
                    gaplessPlayback: true,
                    filterQuality: FilterQuality.medium,
                    excludeFromSemantics: true,
                  ),
                },
              ),
              // The drift in front of the skis.
              Positioned.fill(
                child: CustomPaint(
                  painter: _DriftPainter(
                    crestFromBottom: below,
                    pictureWidth: width,
                    pictureBottomFromBottom: below - height * IdleSkier.sink,
                    height: height,
                    hillDrop: widget.hillDrop,
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// A soft, blurred blue-grey oval on the snow under the skis.
class _ShadowPainter extends CustomPainter {
  _ShadowPainter({
    required this.crestFromBottom,
    required this.centerX,
    required this.width,
  });

  /// [centerX] is how far right of the middle the skis are.
  final double crestFromBottom, centerX, width;

  @override
  void paint(Canvas canvas, Size size) {
    final crest = size.height - crestFromBottom;
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(size.width / 2 + centerX, crest + width * 0.01),
        width: width,
        height: width * 0.18,
      ),
      Paint()
        ..color = const Color(0xFF6F86BF).withValues(alpha: 0.4)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, width * 0.04),
    );
  }

  @override
  bool shouldRepaint(_ShadowPainter old) =>
      old.width != width || old.crestFromBottom != crestFromBottom;
}

/// Lumps of snow in front of the skis, wherever they reach above the
/// hill (the front tip and the back of the other ski, which stick out
/// over where the dome falls away), so they never seem to float. Each
/// lump grows up out of the hill to just above the skis' underside.
/// Their lower parts are the hill's own snow colour, so they blend in.
class _DriftPainter extends CustomPainter {
  _DriftPainter({
    required this.crestFromBottom,
    required this.pictureWidth,
    required this.pictureBottomFromBottom,
    required this.height,
    required this.hillDrop,
  });

  /// [pictureBottomFromBottom]: where the bottom of the skier picture is
  /// at the highest point of the bob.
  final double crestFromBottom, pictureWidth, pictureBottomFromBottom, height;
  final double Function(double dx) hillDrop;

  /// The hill's snow just below the top, in the background picture.
  static const _hillSnow = Color(0xFFEFF4FE);

  /// Each lump: where it is across the picture (0 = left edge, 1 =
  /// right edge) and its size (a fraction of the skier's height).
  static const _lumps = [
    (0.17, 0.022),
    (0.24, 0.03),
    (0.31, 0.026),
    (0.38, 0.02),
    (0.76, 0.024),
    (0.84, 0.03),
    (0.92, 0.03),
    (0.99, 0.024),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final crest = size.height - crestFromBottom;
    final left = size.width / 2 - pictureWidth / 2;
    final pictureTop = size.height - pictureBottomFromBottom - height;
    // Overlapping mounds: together a lumpy bank of snow.
    final drift = Path();
    for (final (x, r) in _lumps) {
      final radius = r * height;
      final halfWidth = radius * 2.2;
      final lumpX = left + x * pictureWidth;
      // The hill top just here.
      final hill = crest + hillDrop(lumpX - size.width / 2);
      // Up to a little above the highest bit of ski this lump covers,
      // or just a low mound if the skis are below the hill here.
      var top = hill - radius * 0.6;
      final ski = IdleSkier.skiTopBetween(
        x - halfWidth * 0.6 / pictureWidth,
        x + halfWidth * 0.6 / pictureWidth,
      );
      if (ski != null) {
        final skiY = pictureTop + ski * height - height * 0.012;
        if (skiY < top) top = skiY;
      }
      drift.addOval(
        Rect.fromLTRB(
          lumpX - halfWidth,
          top,
          lumpX + halfWidth,
          // Reaching below the hill top (where it's the hill's own
          // colour, so unseen).
          hill + radius * 0.6,
        ),
      );
    }
    final merged = Path.combine(PathOperation.union, drift, Path());
    final bounds = merged.getBounds();

    // White on top, fading to the hill's colour at the hill top.
    canvas.drawPath(
      merged,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: const [Colors.white, _hillSnow, _hillSnow],
          stops: [0, ((crest - bounds.top) / bounds.height).clamp(0.0, 1.0), 1],
        ).createShader(bounds),
    );
    // A light blue edge along the tops of the lumps only.
    canvas.save();
    // (Only above the hill top, which curves down like a dome.)
    final aboveHill = Path()..moveTo(0, 0);
    for (var x = 0.0; x <= size.width; x += 8) {
      aboveHill.lineTo(
        x,
        crest + hillDrop(x - size.width / 2) - height * 0.004,
      );
    }
    aboveHill
      ..lineTo(size.width, 0)
      ..close();
    canvas.clipPath(aboveHill);
    canvas.drawPath(
      merged,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = max(1.5, height * 0.006)
        ..strokeJoin = StrokeJoin.round
        ..color = const Color(0xFFA9BCE4),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_DriftPainter old) =>
      old.pictureWidth != pictureWidth ||
      old.pictureBottomFromBottom != pictureBottomFromBottom ||
      old.crestFromBottom != crestFromBottom;
}

// ---------------------------------------------------------------------
// The snow below the hill top.

/// A little life on the plain snow: soft ski tracks curving down from
/// the skier, and a few tiny sparkles that twinkle. Kept faint, so the
/// buttons stay the focus. Sparkles never sit on the [avoid] areas.
class SnowLife extends StatelessWidget {
  const SnowLife({
    super.key,
    required this.crestY,
    required this.avoid,
    this.animate = true,
  });

  final double crestY;
  final List<Rect> avoid;
  final bool animate;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: _Clock(
        animate: animate,
        builder: (context, t) => CustomPaint(
          size: Size.infinite,
          painter: _SnowLifePainter(t, crestY, avoid),
        ),
      ),
    );
  }
}

class _SnowLifePainter extends CustomPainter {
  _SnowLifePainter(this.t, this.crestY, this.avoid);

  final double t, crestY;
  final List<Rect> avoid;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final down = h - crestY; // Height of the snowy area.

    // Ski tracks: pairs of soft grooves. Each is a blue line with a
    // white line just below it, like a dent catching the light.
    void track(Offset a, Offset b, Offset c, Offset d, double gap) {
      for (final side in [-gap / 2, gap / 2]) {
        final path = Path()
          ..moveTo(a.dx + side, a.dy)
          ..cubicTo(b.dx + side, b.dy, c.dx + side, c.dy, d.dx + side, d.dy);
        canvas.drawPath(
          path.shift(const Offset(0, 1.5)),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeWidth = 2.5
            ..color = Colors.white.withValues(alpha: 0.8),
        );
        canvas.drawPath(
          path,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeWidth = 2.5
            ..color = const Color(0xFF8FA6D8).withValues(alpha: 0.35),
        );
      }
    }

    // From under the skier, swooping left, then off the bottom right.
    track(
      Offset(w * 0.5, crestY + down * 0.06),
      Offset(w * 0.12, crestY + down * 0.25),
      Offset(w * 0.15, crestY + down * 0.6),
      Offset(w * 0.75, h + 10),
      w * 0.03,
    );
    // A second, fainter one curving in from the right edge.
    track(
      Offset(w + 10, crestY + down * 0.15),
      Offset(w * 0.8, crestY + down * 0.35),
      Offset(w * 0.95, crestY + down * 0.7),
      Offset(w * 0.45, h + 10),
      w * 0.025,
    );

    // Sparkles: the same spots every time (fixed seed), each twinkling
    // in its own rhythm. Spots on a button are skipped.
    final random = Random(5);
    var placed = 0;
    for (var tries = 0; tries < 60 && placed < 9; tries++) {
      final p = Offset(
        w * (0.04 + random.nextDouble() * 0.92),
        crestY + down * (0.08 + random.nextDouble() * 0.85),
      );
      final speed = 0.6 + random.nextDouble() * 0.8;
      final phase = random.nextDouble() * 2 * pi;
      if (avoid.any((r) => r.inflate(12).contains(p))) continue;
      placed++;
      // Mostly hidden; flashes briefly now and then.
      final glow = pow(max(0.0, sin(t * speed * 2 + phase)), 6).toDouble();
      if (glow < 0.02) continue;
      _sparkle(canvas, p, (3 + w * 0.008) * (0.4 + glow * 0.6), glow);
    }
  }

  /// A tiny four-pointed star.
  void _sparkle(Canvas canvas, Offset c, double r, double alpha) {
    final star = Path()
      ..moveTo(c.dx, c.dy - r)
      ..quadraticBezierTo(c.dx, c.dy, c.dx + r, c.dy)
      ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy + r)
      ..quadraticBezierTo(c.dx, c.dy, c.dx - r, c.dy)
      ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy - r)
      ..close();
    canvas.drawPath(
      star,
      Paint()..color = const Color(0xFF9FD8FF).withValues(alpha: alpha * 0.9),
    );
    canvas.drawCircle(
      c,
      r * 0.25,
      Paint()..color = Colors.white.withValues(alpha: alpha),
    );
  }

  @override
  bool shouldRepaint(_SnowLifePainter old) => old.t != t;
}

// ---------------------------------------------------------------------
// The Play button's pulse.

/// Makes [child] softly pulse (grow a little and back) every few
/// seconds, to invite a tap. Still in between.
class Pulse extends StatelessWidget {
  const Pulse({super.key, required this.child, this.animate = true});

  final Widget child;
  final bool animate;

  /// A pulse lasting [_pulseTime] seconds, once every [_pulseEvery].
  static const _pulseEvery = 3.5;
  static const _pulseTime = 0.7;

  @override
  Widget build(BuildContext context) {
    return _Clock(
      animate: animate,
      builder: (context, t) {
        final inCycle = t % _pulseEvery;
        final grow = animate && inCycle < _pulseTime
            ? 1 + 0.05 * sin(pi * inCycle / _pulseTime)
            : 1.0;
        return Transform.scale(scale: grow, child: child);
      },
    );
  }
}
