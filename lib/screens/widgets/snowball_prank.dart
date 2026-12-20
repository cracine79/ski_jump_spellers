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
//   SnowballSplat  the flying snowball, then the splat on the glass melting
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

  /// The splat stays until this, then melts and slides down, gone by
  /// [end].
  static const slide = 3.1;
  static const end = 5.6;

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
/// then the splat on the glass at [at], which melts and slides down.
/// Draws nothing between throws, and lets touches through.
///
/// The splat is drawn art in two parts (made by
/// tools/build_snowball_art.py): the fluffy splat, and its drips below,
/// which stretch longer as it melts.
class SnowballSplat extends StatefulWidget {
  const SnowballSplat({
    super.key,
    required this.from,
    required this.at,
    required this.size,
  });

  /// Where the snowball leaves the hand, and the middle of the splat.
  final Offset from, at;

  /// How big the splat is: about a third of its width.
  final double size;

  static const top = 'assets/Homepage/title/snowball_splat_top.png';
  static const drips = 'assets/Homepage/title/snowball_splat_drips.png';

  /// The two pictures' sizes (they're the same width).
  static const pictureWidth = 900.0;
  static const topHeight = 690.0;
  static const dripsHeight = 348.0;

  /// How [t] seconds into the throw the splat looks: how far it has slid
  /// down (as a fraction of [size]), how many times longer the drips are,
  /// and how opaque it is.
  static ({double slid, double drip, double opacity}) meltAt(double t) {
    final since = (t - SnowballThrow.hit).clamp(0.0, double.infinity);
    final melt = Curves.easeIn.transform(
      ((t - SnowballThrow.slide) / (SnowballThrow.end - SnowballThrow.slide))
          .clamp(0.0, 1.0),
    );
    return (
      slid: melt * 1.8,
      // The drips creep a little while it sits there, then run.
      drip: 1 + min(since, 1.3) * 0.12 + melt * 1.3,
      // Solid while it starts sliding, then fades: see-through snow
      // looks messy over the skier.
      opacity: 1 - Curves.easeIn.transform(((melt - 0.35) / 0.65).clamp(0, 1)),
    );
  }

  @override
  State<SnowballSplat> createState() => _SnowballSplatState();
}

class _SnowballSplatState extends State<SnowballSplat> {
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Ready before the first throw, so the splat doesn't flash in late.
    precacheImage(const AssetImage(SnowballSplat.top), context);
    precacheImage(const AssetImage(SnowballSplat.drips), context);
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.size;
    final width = r * 3.2;
    final scale = width / SnowballSplat.pictureWidth;
    final topHeight = SnowballSplat.topHeight * scale;
    return IgnorePointer(
      child: ValueListenableBuilder<double?>(
        valueListenable: SnowballThrow.time,
        builder: (context, t, _) {
          if (t == null || t < SnowballThrow.thrown) {
            return const SizedBox.expand();
          }
          final since = t - SnowballThrow.hit;
          // Pops in with a little wobble.
          final pop = since < 0
              ? 0.0
              : since < 0.3
              ? 0.55 + 0.45 * Curves.elasticOut.transform(since / 0.3)
              : 1.0;
          final melt = SnowballSplat.meltAt(t);
          final dripsHeight = SnowballSplat.dripsHeight * scale * melt.drip;
          // The middle of the fluffy part sits at [at], then slides down.
          final left = widget.at.dx - width / 2;
          final top = widget.at.dy + melt.slid * r - topHeight / 2;
          return Stack(
            clipBehavior: Clip.none,
            children: [
              if (since >= 0 && melt.opacity > 0)
                Positioned(
                  left: left,
                  top: top,
                  width: width,
                  height: topHeight + dripsHeight,
                  child: Opacity(
                    opacity: melt.opacity,
                    child: Transform.scale(
                      scale: pop,
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          // Stretched down as it melts. Tucked up a pixel
                          // under the top so no seam shows.
                          Positioned(
                            left: 0,
                            top: topHeight - 1,
                            width: width,
                            height: dripsHeight + 1,
                            child: Image.asset(
                              SnowballSplat.drips,
                              fit: BoxFit.fill,
                              filterQuality: FilterQuality.medium,
                              gaplessPlayback: true,
                              excludeFromSemantics: true,
                            ),
                          ),
                          Positioned(
                            left: 0,
                            top: 0,
                            width: width,
                            height: topHeight,
                            child: Image.asset(
                              SnowballSplat.top,
                              fit: BoxFit.fill,
                              filterQuality: FilterQuality.medium,
                              gaplessPlayback: true,
                              excludeFromSemantics: true,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              // The flying snowball, then "SPLAT!".
              Positioned.fill(
                child: CustomPaint(
                  painter: _SplatPainter(
                    t: t,
                    from: widget.from,
                    at: widget.at,
                    r: r,
                    pop: pop,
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

/// The snowball on its way, then the word "SPLAT!" over the splat.
class _SplatPainter extends CustomPainter {
  _SplatPainter({
    required this.t,
    required this.from,
    required this.at,
    required this.r,
    required this.pop,
  });

  final double t, r, pop;
  final Offset from, at;

  static const _ink = LogoColors.navy;

  /// The splat picture's snow colours, so the snowball matches it.
  static const _shade = Color(0xFFCFE2F7);

  @override
  void paint(Canvas canvas, Size size) {
    if (t < SnowballThrow.hit) {
      _ball(canvas);
    } else {
      _label(canvas);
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

  /// "SPLAT!", tilted, over the fresh splat; gone as it starts to melt.
  void _label(Canvas canvas) {
    final fade = 1 - ((t - SnowballThrow.slide) / 0.3).clamp(0.0, 1.0);
    if (fade <= 0) return;
    final style = TextStyle(
      fontSize: r * 0.62,
      fontWeight: FontWeight.w900,
      letterSpacing: 2,
    );
    canvas.save();
    canvas.translate(at.dx, at.dy - r * 1.95);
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
          text: 'SPLAT!',
          style: style.copyWith(foreground: paint),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(-tp.width / 2, -tp.height / 2));
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_SplatPainter old) =>
      old.t != t || old.from != from || old.at != at || old.r != r;
}
