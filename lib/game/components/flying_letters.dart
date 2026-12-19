import 'dart:math';
import 'dart:ui' hide TextStyle;

import 'package:flame/components.dart';
import 'package:flutter/painting.dart' show TextPainter, TextSpan, TextStyle;

import '../ski_game.dart';
import '../theme.dart';

/// The letters from a jump's sign flying in an arc into the gap of the
/// word above the skier, shrinking as they go and leaving a sparkly trail.
///
/// Wrong letters ([bounceOff]) never go in: they fly at the gap, bonk
/// off just above it, and tumble away (turning red and fading), so the
/// wrong spelling is never shown in the word.
///
/// It's only a picture: the jump director decides when they arrive.
class FlyingLetters extends Component with HasGameReference<SkiGame> {
  FlyingLetters({
    required this.letters,
    required this.from,
    required this.fromFontSize,
    required this.duration,
    this.bounceOff = false,
  }) : super(priority: 17);

  final String letters;
  final Offset from;
  final double fromFontSize;

  /// Seconds (game time) from the sign to the gap.
  final double duration;

  /// Wrong letters: bounce off the gap instead of going in.
  final bool bounceOff;

  /// Seconds (game time) the bounced letters tumble before they're gone.
  /// (Usually in slow motion, so it looks longer.)
  static const double tumbleTime = 0.55;

  double _t = 0;
  TextPainter? _fill, _outline, _redFill;

  /// Where they bounced off and how big they were then (set on the bonk).
  Offset? _bonkAt;
  double _bonkFont = 30;

  /// Bounce off to the left (-1) or right (1): away from the middle of
  /// the screen, so they fly clear of the word.
  double _side = 1;

  @override
  void update(double dt) {
    super.update(dt);
    _t += dt;
    if (_t >= duration + (bounceOff ? tumbleTime : 0)) removeFromParent();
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
    var (to, toFont) = _target;
    // Wrong letters stop just short of the gap (they never get in).
    if (bounceOff) to = to.translate(0, -toFont * 0.75);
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
    if (bounceOff && _t >= duration) {
      _renderTumble(canvas);
      return;
    }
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

  /// After the bonk: squashed for a moment, then flung up and away to the
  /// side, spinning, falling, turning red and fading.
  void _renderTumble(Canvas canvas) {
    if (_bonkAt == null) {
      final (_, toFont) = _target;
      _bonkAt = _at(1);
      _bonkFont = toFont;
      _side = _bonkAt!.dx < game.size.x / 2 ? -1 : 1;
    }
    final t = _t - duration;
    final life = (t / tumbleTime).clamp(0.0, 1.0);
    final u = _bonkFont * 9; // Speed, in letter sizes a second.
    final at =
        _bonkAt! +
        Offset(_side * u * 0.9 * t, -u * 1.1 * t + u * 5.5 * t * t);
    // A quick squash on impact, then normal size, shrinking as it goes.
    final squash = t < 0.06 ? 1 - 0.35 * sin(t / 0.06 * pi) : 1.0;
    final scale = _bonkFont / 64 * (1 - 0.3 * life);

    // A little burst of stars where they hit.
    if (life < 0.5) {
      for (var i = 0; i < 6; i++) {
        final a = i / 6 * pi * 2;
        final r = _bonkFont * (0.6 + 1.4 * life);
        canvas.drawCircle(
          _bonkAt! + Offset(cos(a) * r, sin(a) * r * 0.6),
          _bonkFont * 0.1 * (1 - life * 2),
          GameStyle.fill(Palette.snowHighlight),
        );
      }
    }

    _fill ??= _painter(PaintingStyle.fill);
    _outline ??= _painter(PaintingStyle.stroke);
    _redFill ??= _painter(PaintingStyle.fill, color: Palette.red);
    canvas.saveLayer(
      null,
      Paint()..color = Palette.ink.withValues(alpha: 1 - life * life),
    );
    canvas.translate(at.dx, at.dy);
    canvas.rotate(_side * t * 9);
    canvas.scale(scale * (2 - squash), scale * squash);
    final offset = Offset(-_fill!.width / 2, -_fill!.height / 2);
    _outline!.paint(canvas, offset);
    (t < 0.05 ? _fill! : _redFill!).paint(canvas, offset);
    canvas.restore();
  }

  TextPainter _painter(PaintingStyle style, {Color color = Palette.yellow}) {
    return TextPainter(
      text: TextSpan(
        text: letters,
        style: TextStyle(
          fontSize: 64,
          fontWeight: FontWeight.w900,
          color: style == PaintingStyle.fill ? color : null,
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
