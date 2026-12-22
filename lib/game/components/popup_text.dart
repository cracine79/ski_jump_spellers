import 'dart:math';
import 'dart:ui' hide TextStyle;

import 'package:flame/components.dart';
import 'package:flutter/painting.dart' show TextPainter, TextSpan, TextStyle;

import '../ski_game.dart';
import '../theme.dart';

/// Chunky text that pops up, floats upward and fades: "+150", or a
/// trick's name in bouncy letters ("360 TAIL GRAB!"). Kept smaller than
/// the word sign, and drawn behind it: the spelling word is the star.
class PopupText extends Component with HasGameReference<SkiGame> {
  PopupText(
    this.text, {
    required this.at,
    this.color = Palette.yellow,
    this.big = false,
    this.bouncy = false,
    this.fontSize,
    this.realTime = false,
    this.lifeSeconds = 1.3,
  }) : super(priority: 14); // Behind the word sign (15).

  /// Letter size, if not the usual (the picked bonus trick is bigger).
  final double? fontSize;

  /// Counts its time on the clock, not game time (so it doesn't hang
  /// around for ages in slow motion).
  final bool realTime;

  /// Seconds on screen.
  final double lifeSeconds;

  final String text;
  final Offset at;
  final Color color;
  final bool big;

  /// Springs in with a wobbly bounce and a little wiggle (trick names).
  final bool bouncy;

  double get life => lifeSeconds;

  double _t = 0;
  TextPainter? _fill, _outline;

  @override
  void update(double dt) {
    super.update(dt);
    _t += realTime ? dt / max(game.timeScale, 0.05) : dt;
    if (_t >= life) removeFromParent();
  }

  @override
  void render(Canvas canvas) {
    final size = fontSize ?? (bouncy ? 28.0 : (big ? 27.0 : 24.0));
    _fill ??= _painter(size, outline: false);
    _outline ??= _painter(size, outline: true);

    final p = _t / life;
    final pop = bouncy
        ? (p < 0.35 ? _elastic(p / 0.35) : 1.0)
        : (p < 0.15 ? _easeOutBack(p / 0.15) : 1.0);
    final alpha = p < 0.7 ? 1.0 : 1 - (p - 0.7) / 0.3;
    final rise = 50 * p;

    // Long text (like "360 SPREAD EAGLE!") shrinks to fit narrow screens,
    // then stays fully on screen.
    final fit = min(1.0, (game.size.x - 20) / _fill!.width);
    final halfWidth = _fill!.width * fit / 2;
    final x = at.dx
        .clamp(
          halfWidth + 10,
          max(halfWidth + 10, game.size.x - halfWidth - 10),
        )
        .toDouble();
    canvas.saveLayer(
      null,
      Paint()..color = Palette.ink.withValues(alpha: alpha),
    );
    canvas.translate(x, at.dy - rise);
    canvas.scale(pop * fit);
    canvas.rotate(
      bouncy ? -0.06 + sin(_t * 9) * 0.05 * (1 - p) : (big ? -0.06 : 0),
    );
    final offset = Offset(-_fill!.width / 2, -_fill!.height / 2);
    _outline!.paint(canvas, offset);
    _fill!.paint(canvas, offset);
    canvas.restore();
  }

  TextPainter _painter(double size, {required bool outline}) {
    return TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontSize: size,
          fontWeight: FontWeight.w900,
          letterSpacing: 1,
          color: outline ? null : color,
          foreground: outline
              ? (Paint()
                  ..style = PaintingStyle.stroke
                  ..strokeWidth = size / 5
                  ..strokeJoin = StrokeJoin.round
                  ..color = Palette.ink)
              : null,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
  }

  /// Overshoots and wobbles before settling at 1, like a spring.
  static double _elastic(double t) {
    if (t <= 0) return 0;
    if (t >= 1) return 1;
    return pow(2, -10 * t) * sin((t * 10 - 0.75) * (2 * pi / 3)) + 1;
  }

  static double _easeOutBack(double t) {
    const c1 = 1.70158, c3 = c1 + 1;
    final u = t - 1;
    return 1 + c3 * u * u * u + c1 * u * u;
  }
}
