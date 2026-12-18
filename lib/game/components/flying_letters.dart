import 'dart:math';
import 'dart:ui' hide TextStyle;

import 'package:flame/components.dart';
import 'package:flutter/painting.dart' show TextPainter, TextSpan, TextStyle;

import '../ski_game.dart';
import '../theme.dart';

/// The letters from a jump's sign flying in an arc into the gap of the
/// word above the skier, shrinking as they go and leaving a sparkly trail.
///
/// It's only a picture: the jump director decides when they arrive.
class FlyingLetters extends Component with HasGameReference<SkiGame> {
  FlyingLetters({
    required this.letters,
    required this.from,
    required this.fromFontSize,
    required this.duration,
  }) : super(priority: 17);

  final String letters;
  final Offset from;
  final double fromFontSize;

  /// Seconds (game time) from the sign to the gap.
  final double duration;

  double _t = 0;
  TextPainter? _fill, _outline;

  @override
  void update(double dt) {
    super.update(dt);
    _t += dt;
    if (_t >= duration) removeFromParent();
  }

  /// Where the gap is now: it moves with the skier, so ask every frame.
  (Offset, double) get _target {
    final sign = game.wordSign;
    final center = sign?.gapCenter;
    if (center != null) return (center, sign!.gapFontSize);
    final skier = game.skier;
    return (Offset(skier.x, skier.y - skier.size.y), 30);
  }

  Offset _at(double p) {
    final (to, _) = _target;
    // A curve that rises a little before swooping down into the gap.
    final control = Offset(
      (from.dx + to.dx) / 2,
      min(from.dy, to.dy) - (to.dy - from.dy).abs() * 0.35 - 30,
    );
    final q = 1 - p;
    return from * (q * q) + control * (2 * q * p) + to * (p * p);
  }

  @override
  void render(Canvas canvas) {
    final p = _easeInOut((_t / duration).clamp(0.0, 1.0));
    final (_, toFont) = _target;
    final fontSize = fromFontSize + (toFont - fromFontSize) * p;

    // Sparkle trail behind the letters.
    for (var i = 1; i <= 5; i++) {
      final back = (p - i * 0.06);
      if (back <= 0) break;
      final at = _at(back);
      canvas.drawCircle(
        at,
        fontSize * 0.12 * (1 - i / 6),
        GameStyle.fill(Palette.yellow.withValues(alpha: 0.8 * (1 - i / 6))),
      );
    }

    _fill ??= _painter(PaintingStyle.fill);
    _outline ??= _painter(PaintingStyle.stroke);
    final at = _at(p);
    final scale = fontSize / 64;
    canvas.save();
    canvas.translate(at.dx, at.dy);
    canvas.rotate(sin(p * pi) * 0.25); // A little wobble mid-flight.
    canvas.scale(scale);
    final offset = Offset(-_fill!.width / 2, -_fill!.height / 2);
    _outline!.paint(canvas, offset);
    _fill!.paint(canvas, offset);
    canvas.restore();
  }

  TextPainter _painter(PaintingStyle style) {
    return TextPainter(
      text: TextSpan(
        text: letters,
        style: TextStyle(
          fontSize: 64,
          fontWeight: FontWeight.w900,
          color: style == PaintingStyle.fill ? Palette.yellow : null,
          foreground: style == PaintingStyle.stroke
              ? (Paint()
                  ..style = PaintingStyle.stroke
                  ..strokeWidth = 10
                  ..strokeJoin = StrokeJoin.round
                  ..color = Palette.ink)
              : null,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
  }

  static double _easeInOut(double t) =>
      t < 0.5 ? 2 * t * t : 1 - pow(-2 * t + 2, 2) / 2;
}
