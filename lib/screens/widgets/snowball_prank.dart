import 'dart:async';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../game/theme.dart';
import '../../logic/badges.dart';
import '../../services/sound_effects.dart';
import '../trophies_screen.dart' show showBadgeDetails;
import 'glossy_button.dart' show LogoColors;

// A secret: leave the start screen alone for a minute and the skier
// packs a snowball and throws it at the screen. SPLAT! It slides down and
// melts away, and the first time earns the Snowball Surprise badge.
//
//   SnowballThrow  the timeline, and how far into a throw we are
//   SnowballPrank  wraps the start screen: the idle timer, and starts a throw
//   SnowballSplat  draws the flying snowball and the splat on the glass
//
// IdleSkier (start_widgets.dart) shows the throwing pictures while
// [SnowballThrow.time] says so.

/// The throw's timeline, in seconds from the start.
abstract final class SnowballThrow {
  /// Seconds into the throw now, or null when there isn't one.
  static final ValueNotifier<double?> time = ValueNotifier(null);

  /// Packing the snowball (picture 1) until this, then winding up
  /// (picture 2) until [thrown], then the throw (picture 3) until
  /// [backToWaving].
  static const windUp = 0.9;
  static const thrown = 1.5;
  static const backToWaving = 2.6;

  /// The snowball flies from the hand until it hits the screen.
  static const hit = 1.8;

  /// The splat stays until this, then slides down and fades by [end].
  static const slide = 3.2;
  static const end = 4.8;

  /// Which throwing picture (0, 1 or 2) to show [t] seconds in, or null
  /// to show the waving ones.
  static int? frameAt(double? t) {
    if (t == null || t >= backToWaving) return null;
    if (t < windUp) return 0;
    if (t < thrown) return 1;
    return 2;
  }
}

/// Wraps the start screen: after [idleTime] with no touches, the skier
/// throws a snowball at the screen. Any touch starts the wait again. Only
/// while the start screen is showing (not under another screen) and
/// [animate] is on (it's off in tests).
class SnowballPrank extends StatefulWidget {
  const SnowballPrank({
    super.key,
    required this.child,
    this.animate = true,
    this.idleTime = const Duration(seconds: 60),
    this.badgeStore,
  });

  final Widget child;
  final bool animate;
  final Duration idleTime;

  /// Where badges are saved (the device's, unless a test gives one).
  final BadgeStore? badgeStore;

  @override
  State<SnowballPrank> createState() => _SnowballPrankState();
}

class _SnowballPrankState extends State<SnowballPrank>
    with SingleTickerProviderStateMixin {
  Timer? _idle;
  late final AnimationController _throw =
      AnimationController(
          vsync: this,
          duration: Duration(milliseconds: (SnowballThrow.end * 1000).round()),
        )
        ..addListener(_tick)
        ..addStatusListener((status) {
          if (status == AnimationStatus.completed) _finished();
        });
  bool _splatted = false;

  @override
  void initState() {
    super.initState();
    _wait();
  }

  @override
  void dispose() {
    _idle?.cancel();
    _throw.dispose();
    SnowballThrow.time.value = null;
    super.dispose();
  }

  void _wait() {
    _idle?.cancel();
    if (!widget.animate) return;
    _idle = Timer(widget.idleTime, _start);
  }

  void _poke() {
    if (!_throw.isAnimating) _wait();
  }

  void _start() {
    if (!mounted) return;
    // Under another screen, or the app in the background: wait again.
    final showing = ModalRoute.of(context)?.isCurrent ?? true;
    final awake =
        WidgetsBinding.instance.lifecycleState == null ||
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
    if (!showing || !awake) {
      _wait();
      return;
    }
    _splatted = false;
    unawaited(MenuSounds.throwSwoosh());
    _throw.forward(from: 0);
  }

  void _tick() {
    final t = _throw.value * SnowballThrow.end;
    SnowballThrow.time.value = t;
    if (!_splatted && t >= SnowballThrow.hit) {
      _splatted = true;
      unawaited(MenuSounds.splat());
      unawaited(HapticFeedback.mediumImpact());
    }
  }

  Future<void> _finished() async {
    SnowballThrow.time.value = null;
    _wait();
    final badge = await BadgeBook.awardNow(
      widget.badgeStore ?? DeviceBadgeStore(),
      snowballSurpriseId,
    );
    if (badge == null || !mounted) return;
    unawaited(MenuSounds.fanfare());
    await showBadgeDetails(context, badge: badge, level: 1);
    _wait();
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => _poke(),
      child: widget.child,
    );
  }
}

/// The snowball flying from the skier's hand ([from]) at the screen,
/// then the splat on the glass at [at], which slides down and melts.
/// Draws nothing between throws, and lets touches through.
class SnowballSplat extends StatelessWidget {
  const SnowballSplat({
    super.key,
    required this.from,
    required this.at,
    required this.size,
  });

  /// Where the snowball leaves the hand, and the middle of the splat.
  final Offset from, at;

  /// The splat's radius.
  final double size;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: ValueListenableBuilder<double?>(
        valueListenable: SnowballThrow.time,
        builder: (context, t, _) => t == null || t < SnowballThrow.thrown
            ? const SizedBox.expand()
            : CustomPaint(
                size: Size.infinite,
                painter: _SplatPainter(t: t, from: from, at: at, r: size),
              ),
      ),
    );
  }
}

class _SplatPainter extends CustomPainter {
  _SplatPainter({
    required this.t,
    required this.from,
    required this.at,
    required this.r,
  });

  final double t, r;
  final Offset from, at;

  static const _ink = LogoColors.navy;
  static const _shade = Color(0xFFC8DFF7);
  static const _deep = Color(0xFFA0C3EB);

  @override
  void paint(Canvas canvas, Size size) {
    if (t < SnowballThrow.hit) {
      _ball(canvas);
    } else {
      _splat(canvas);
    }
  }

  /// The snowball on its way, growing as it comes at the screen.
  void _ball(Canvas canvas) {
    final f =
        ((t - SnowballThrow.thrown) /
                (SnowballThrow.hit - SnowballThrow.thrown))
            .clamp(0.0, 1.0);
    // A little arc up on the way.
    final pos = Offset.lerp(from, at, f)! - Offset(0, sin(f * pi) * r * 0.5);
    final radius = r * (0.08 + 0.42 * f * f);
    canvas.drawCircle(pos, radius + r * 0.035, Paint()..color = _ink);
    canvas.drawCircle(pos, radius, Paint()..color = _shade);
    canvas.drawCircle(
      pos - Offset(radius * 0.2, radius * 0.2),
      radius * 0.72,
      Paint()..color = Colors.white,
    );
  }

  /// A lumpy round blob, the same every time for the same [seed].
  static Path _blob(Offset c, double r, int seed, {int lobes = 14}) {
    final random = Random(seed);
    final amps = [
      for (var i = 0; i < lobes; i++) 0.88 + random.nextDouble() * 0.3,
    ];
    final path = Path();
    const steps = 120;
    for (var i = 0; i <= steps; i++) {
      final a = i / steps * 2 * pi;
      final u = a / (2 * pi) * lobes;
      final k = u.floor() % lobes;
      final s = (1 - cos((u - u.floor()) * pi)) / 2;
      final rr = r * (amps[k] * (1 - s) + amps[(k + 1) % lobes] * s);
      final p = c + Offset(cos(a) * rr, sin(a) * rr);
      i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
    }
    return path..close();
  }

  void _splat(Canvas canvas) {
    final since = t - SnowballThrow.hit;
    // Pops in with a little wobble.
    final pop = since < 0.25
        ? 0.6 + 0.4 * Curves.elasticOut.transform((since / 0.25).clamp(0, 1))
        : 1.0;
    // Then slides down and melts away.
    final melt =
        ((t - SnowballThrow.slide) / (SnowballThrow.end - SnowballThrow.slide))
            .clamp(0.0, 1.0);
    final drop = Curves.easeIn.transform(melt) * r * 2.4;
    final drip = 1 + since.clamp(0, 1.4) * 0.5 + melt * 1.5;
    // Solid while it starts sliding, then fades: see-through snow looked
    // messy over the skier.
    final opacity =
        1 - Curves.easeIn.transform(((melt - 0.35) / 0.65).clamp(0.0, 1.0));
    if (opacity <= 0) return;

    final c = at + Offset(0, drop);
    final rr = r * pop;
    var shape = _blob(c, rr, 5);
    final random = Random(11);
    for (var i = 0; i < 10; i++) {
      final a = i / 10 * 2 * pi + (random.nextDouble() - 0.5) * 0.4;
      final dist = rr * (1.22 + random.nextDouble() * 0.33);
      final s = rr * (0.06 + random.nextDouble() * 0.07);
      if (sin(a) > 0.6) continue; // None below: the drips are there.
      shape = Path.combine(
        PathOperation.union,
        shape,
        Path()..addOval(
          Rect.fromCircle(
            center: c + Offset(cos(a) * dist, sin(a) * dist),
            radius: s,
          ),
        ),
      );
    }
    for (final (x, l, w) in const [
      (-0.5, 0.55, 0.12),
      (-0.12, 0.95, 0.15),
      (0.3, 0.7, 0.11),
      (0.62, 0.4, 0.09),
    ]) {
      final dx = c.dx + rr * x;
      final top = c.dy + rr * 0.5;
      final bottom = top + rr * (0.5 + l * 0.6 * drip);
      shape = Path.combine(
        PathOperation.union,
        shape,
        Path()
          ..addRRect(
            RRect.fromLTRBR(
              dx - w * rr,
              top,
              dx + w * rr,
              bottom,
              Radius.circular(w * rr),
            ),
          )
          ..addOval(
            Rect.fromCircle(center: Offset(dx, bottom), radius: w * rr * 1.3),
          ),
      );
    }

    canvas.saveLayer(
      null,
      Paint()..color = Colors.white.withValues(alpha: opacity),
    );
    canvas.drawPath(
      shape,
      Paint()
        ..color = _ink
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.07
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.drawPath(shape, Paint()..color = _shade);
    // The bright, fluffy front of it.
    canvas.save();
    canvas.clipPath(shape);
    canvas.drawPath(
      _blob(c - Offset(rr * 0.1, rr * 0.12), rr * 0.8, 5),
      Paint()..color = Colors.white,
    );
    canvas.restore();
    final dots = Random(3);
    for (var i = 0; i < 16; i++) {
      final a = dots.nextDouble() * 2 * pi;
      final dist = rr * (0.15 + dots.nextDouble() * 0.55);
      canvas.drawCircle(
        c + Offset(cos(a) * dist, sin(a) * dist * 0.8),
        rr * (0.025 + dots.nextDouble() * 0.025),
        Paint()..color = _deep,
      );
    }
    canvas.restore();

    // SPLAT!, tilted, while it's fresh.
    if (melt == 0 || since < 1.0) {
      final label = TextSpan(
        text: 'SPLAT!',
        style: TextStyle(
          fontSize: r * 0.62,
          fontWeight: FontWeight.w900,
          letterSpacing: 2,
        ),
      );
      final fade = (1 - ((t - SnowballThrow.slide) / 0.3).clamp(0.0, 1.0));
      canvas.save();
      canvas.translate(at.dx, at.dy - r * 1.55);
      canvas.rotate(-0.14);
      canvas.scale(pop);
      for (final paint in [
        Paint()
          ..color = _ink.withValues(alpha: fade)
          ..style = PaintingStyle.stroke
          ..strokeWidth = r * 0.12
          ..strokeJoin = StrokeJoin.round,
        Paint()..color = Palette.yellow.withValues(alpha: fade),
      ]) {
        final tp = TextPainter(
          text: TextSpan(
            text: label.text,
            style: label.style!.copyWith(foreground: paint),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(canvas, Offset(-tp.width / 2, -tp.height / 2));
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_SplatPainter old) =>
      old.t != t || old.from != from || old.at != at || old.r != r;
}
