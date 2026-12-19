import 'dart:math';
import 'dart:ui';

import 'package:flame/components.dart';

import '../ski_game.dart';
import '../theme.dart';
import '../../logic/themes.dart';

/// The snowy slope, drawn in perspective:
///  - the groomed run narrowing toward the top, shaded blue at its edges
///    and in the distance
///  - little snow bumps (kept near the edges so the middle stays clear)
///  - sparkles that twinkle
///  - fluffy snowbanks along the edges
///  - a sunset glow on the horizon
class SnowBackground extends Component with HasGameReference<SkiGame> {
  SnowBackground() : super(priority: -10);

  final Random _random = Random(7);
  final List<_Bump> _bumps = [];
  final List<_Sparkle> _sparkles = [];

  /// Bumps and sparkles repeat every [_loop] depth units.
  static const double _loop = 1.3;

  @override
  void onGameResize(Vector2 size) {
    super.onGameResize(size);
    final hw = SkiGame.pisteHalfWidthFor(size.x);
    final sideReach = size.x; // Far enough to reach the screen edge up top.

    _bumps.clear();
    for (var i = 0; i < 46; i++) {
      final side = _random.nextBool() ? 1 : -1;
      _bumps.add(
        _Bump(
          x: side * (hw * 0.82 + _random.nextDouble() * (sideReach - hw * 0.8)),
          z: _random.nextDouble() * _loop,
          width: 22 + _random.nextDouble() * 30,
        ),
      );
    }

    _sparkles.clear();
    for (var i = 0; i < 70; i++) {
      _sparkles.add(
        _Sparkle(
          x: (_random.nextDouble() * 2 - 1) * sideReach,
          z: _random.nextDouble() * _loop,
          size: 2 + _random.nextDouble() * 2.5,
          phase: _random.nextDouble() * pi * 2,
          speed: 2 + _random.nextDouble() * 3,
        ),
      );
    }
  }

  @override
  void render(Canvas canvas) {
    final w = game.size.x, h = game.size.y;
    final hw = game.pisteHalfWidth;
    // The part of the slope on screen (it shifts when the camera pans).
    final top = game.viewTop, bottom = game.viewBottom;

    // Off-piste snow, then the run as a trapezoid (narrow at the top).
    canvas.drawRect(
      Rect.fromLTRB(0, top, w, bottom),
      GameStyle.fill(Scene.snowShade),
    );
    canvas.drawPath(_band(-1, 1, hw, top, bottom), GameStyle.fill(Scene.snow));

    // Blue shading towards each edge of the run, in soft steps.
    final shade = GameStyle.fill(Scene.snowShade.withValues(alpha: 0.35));
    for (final inner in [0.72, 0.84, 0.93]) {
      canvas.drawPath(_band(-1, -inner, hw, top, bottom), shade);
      canvas.drawPath(_band(inner, 1, hw, top, bottom), shade);
    }

    _drawBumps(canvas);
    _drawSparkles(canvas);

    // Distant snow looks bluer (a bit of "air" between us and it).
    canvas.drawRect(
      Rect.fromLTWH(0, top, w, h * 0.45),
      Paint()
        ..shader = Gradient.linear(Offset(0, top), Offset(0, top + h * 0.45), [
          Scene.snowShadow.withValues(alpha: 0.45),
          Scene.snowShadow.withValues(alpha: 0),
        ]),
    );

    _drawBanks(canvas, hw);

    // The theme's glow on the horizon: a sunset, or the northern lights
    // gently rippling (brighter and deeper by turns).
    final ripple = Scene.glowShimmer ? sin(game.time * 0.9) : 0.0;
    final shimmer = 1 + ripple * 0.25;
    canvas.drawRect(
      Rect.fromLTWH(0, top, w, h * (0.3 + ripple * 0.04)),
      Paint()
        ..shader = Gradient.linear(
          Offset(0, top),
          Offset(0, top + h * 0.3),
          [
            Scene.glowTop.withValues(alpha: Scene.glowTop.a * shimmer),
            Scene.glowFade,
            Scene.glowFade.withValues(alpha: 0),
          ],
          [0, 0.5, 1],
        ),
    );
  }

  /// A strip of the slope between two fractions of the run's half-width
  /// (-1 = left edge, 1 = right edge), from the top to the bottom of the
  /// screen. Perspective lines are straight, so 4 corners are enough.
  Path _band(double from, double to, double hw, double top, double bottom) {
    final dTop = game.depthAtY(top), dBottom = game.depthAtY(bottom);
    return Path()
      ..moveTo(game.screenX(from * hw, dTop), top)
      ..lineTo(game.screenX(to * hw, dTop), top)
      ..lineTo(game.screenX(to * hw, dBottom), bottom)
      ..lineTo(game.screenX(from * hw, dBottom), bottom)
      ..close();
  }

  /// Turns a repeating z position into a depth that slides toward us.
  double _loopDepth(double z) =>
      game.nearDepth - 0.08 + (z - game.traveled) % _loop;

  void _drawBumps(Canvas canvas) {
    for (final b in _bumps) {
      final d = _loopDepth(b.z);
      final p = game.project(b.x, d).toOffset();
      final bw = b.width / d, bh = b.width * 0.32 / d;
      // Lavender shadow on the lower right, bright snow on the upper left.
      canvas.drawOval(
        Rect.fromCenter(
          center: p + Offset(bw * 0.12, bh * 0.25),
          width: bw,
          height: bh,
        ),
        GameStyle.fill(Scene.snowShadow.withValues(alpha: 0.8)),
      );
      canvas.drawOval(
        Rect.fromCenter(
          center: p - Offset(bw * 0.06, bh * 0.1),
          width: bw * 0.85,
          height: bh * 0.75,
        ),
        GameStyle.fill(Scene.snowHighlight),
      );
    }
  }

  void _drawSparkles(Canvas canvas) {
    final t = game.time;
    for (final s in _sparkles) {
      // Each sparkle fades in and out at its own pace.
      final twinkle = sin(t * s.speed + s.phase);
      if (twinkle < 0.2) continue;
      final d = _loopDepth(s.z);
      final c = game.project(s.x, d).toOffset();
      final r = s.size * twinkle / d;
      final star = Path()
        ..moveTo(c.dx, c.dy - r)
        ..quadraticBezierTo(c.dx, c.dy, c.dx + r, c.dy)
        ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy + r)
        ..quadraticBezierTo(c.dx, c.dy, c.dx - r, c.dy)
        ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy - r);
      canvas.drawPath(star, GameStyle.fill(Scene.snowHighlight));
    }
  }

  /// Fluffy banks down each edge (overlapping circles: outlines first,
  /// then fills, so only the outer outline shows).
  void _drawBanks(Canvas canvas, double hw) {
    final step = game.pixelsToDepth(14);
    final first = ((game.traveled + game.nearDepth - 0.1) / step).floor();
    final last = ((game.traveled + game.farDepth + 0.1) / step).ceil();

    final circles = <(Offset, double)>[];
    for (var k = last; k >= first; k--) {
      final d = k * step - game.traveled;
      if (d <= 0.05) continue;
      final wobble = sin(k * 0.45) * 3;
      for (final side in [-1, 1]) {
        circles.add((game.project(side * (hw + wobble), d).toOffset(), 10 / d));
      }
    }

    final outline = GameStyle.stroke(
      color: Palette.inkSoft,
      width: GameStyle.softOutline * 2,
    );
    for (final (c, r) in circles) {
      canvas.drawCircle(c, r, outline);
    }
    final shadow = GameStyle.fill(Scene.snowShadow);
    for (final (c, r) in circles) {
      canvas.drawCircle(c + Offset(0, r * 0.3), r, shadow);
    }
    final snow = GameStyle.fill(Scene.snowHighlight);
    for (final (c, r) in circles) {
      canvas.drawCircle(c, r, snow);
    }
  }
}

class _Bump {
  _Bump({required this.x, required this.z, required this.width});
  final double x;
  final double z;
  final double width;
}

class _Sparkle {
  _Sparkle({
    required this.x,
    required this.z,
    required this.size,
    required this.phase,
    required this.speed,
  });
  final double x;
  final double z;
  final double size;
  final double phase;
  final double speed;
}
