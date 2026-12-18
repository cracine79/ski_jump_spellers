import 'dart:math';
import 'dart:ui' hide TextStyle;

import 'package:flame/components.dart';
import 'package:flutter/painting.dart' show TextPainter, TextSpan, TextStyle;

import '../../logic/jump_round.dart';
import '../game_settings.dart';
import '../ski_game.dart';
import '../theme.dart';

/// Shared sizes for a jump, in world pixels (as they'd look at the
/// skier's depth).
abstract final class JumpSize {
  /// Length of the ramp along the slope.
  static const double length = 70;

  /// Height of the lip (and of the ridge's crest).
  static const double lipHeight = 38;

  /// How high the floating letters hover above the lip. Low, so they meet
  /// their jump soon after it comes into view, and are right by the word
  /// when the skier takes off.
  static const double floatHeight = 60;

  /// Size of the floating letters when they reach the skier.
  static const double fontSize = 64;
}

/// A ski jump cut into the ridge in one lane. Its letters float above it
/// (see [JumpLetters]).
///
/// It lives in the scenery layer, drawn in depth order: after the ridge,
/// before anything nearer.
class JumpRamp extends Component with HasGameReference<SkiGame> {
  JumpRamp({required this.option, required this.worldZ})
    : super(priority: -(worldZ * 10000).round());

  final JumpOption option;

  /// World z of the bottom (start) of the ramp.
  final double worldZ;

  double get _lipZ => worldZ + game.pixelsToDepth(JumpSize.length);

  @override
  void update(double dt) {
    super.update(dt);
    if (game.yAtDepth(_lipZ - game.traveled) > game.viewBottom + 40) {
      removeFromParent();
    }
  }

  @override
  void render(Canvas canvas) {
    final d0 = worldZ - game.traveled;
    if (d0 <= 0.15) return;
    final d1 = _lipZ - game.traveled;
    const lip = JumpSize.lipHeight;

    final cx = game.laneWorldX(option.lane);
    final hw = game.laneWidth * 0.37;

    Offset at(double x, double d, [double up = 0]) {
      final p = game.project(x, d);
      return Offset(p.x, p.y - up / d);
    }

    final baseL = at(cx - hw, d0), baseR = at(cx + hw, d0);
    final groundL = at(cx - hw, d1), groundR = at(cx + hw, d1);
    final lipL = at(cx - hw, d1, lip), lipR = at(cx + hw, d1, lip);
    final mid = (d0 + d1) / 2;

    // Side wall facing us (for jumps left or right of the middle).
    if (cx.abs() > 1) {
      final inner = cx < 0;
      final wall = Path()
        ..addPolygon([
          inner ? baseR : baseL,
          inner ? groundR : groundL,
          inner ? lipR : lipL,
        ], true);
      canvas.drawPath(wall, GameStyle.fill(Palette.red));
      canvas.drawPath(wall, GameStyle.stroke());
    }

    // The ramp face: packed snow shaded toward the lip, sky-blue rails.
    final face = Path()..addPolygon([baseL, baseR, lipR, lipL], true);
    canvas.drawPath(
      face,
      Paint()
        ..shader = Gradient.linear((baseL + baseR) / 2, (lipL + lipR) / 2, [
          Palette.snowShade,
          Palette.snowHighlight,
        ]),
    );
    final rail = hw * 0.16;
    for (final (outer, inner) in [
      (cx - hw, cx - hw + rail),
      (cx + hw, cx + hw - rail),
    ]) {
      canvas.drawPath(
        Path()..addPolygon([
          at(outer, d0),
          at(inner, d0),
          at(inner, d1, lip),
          at(outer, d1, lip),
        ], true),
        GameStyle.fill(Palette.sky),
      );
    }

    // Two red arrows pointing up the ramp.
    for (final t in [0.3, 0.68]) {
      final d = d0 + (d1 - d0) * t, up = lip * t;
      final dTip = d0 + (d1 - d0) * (t + 0.22), upTip = lip * (t + 0.22);
      final arrow = Path()
        ..addPolygon([
          at(cx - hw * 0.42, d, up),
          at(cx, dTip, upTip),
          at(cx + hw * 0.42, d, up),
        ], false);
      canvas.drawPath(
        arrow,
        GameStyle.stroke(width: GameStyle.outline * 2 + 5 / mid),
      );
      canvas.drawPath(
        arrow,
        GameStyle.stroke(color: Palette.red, width: 5 / mid),
      );
    }
    canvas.drawPath(face, GameStyle.stroke());

    // A chunky rounded lip.
    canvas.drawLine(
      lipL,
      lipR,
      GameStyle.stroke(width: GameStyle.outline + 7 / d1),
    );
    canvas.drawLine(
      lipL,
      lipR,
      GameStyle.stroke(color: Palette.snowHighlight, width: 7 / d1),
    );
  }
}

/// A jump's letter option, floating in the air in its lane.
///
/// The letters appear as soon as the jumps are sent, waiting near the top
/// of the screen while their jump is still out of sight. When the jump
/// comes into view and gets close, the letters ride down with it, hovering
/// above its lip. So they're readable for the whole approach.
///
/// At takeoff the chosen letters fly into the word (see the jump director);
/// the others fade away.
class JumpLetters extends Component with HasGameReference<SkiGame> {
  // Drawn behind the skier (who is nearer) and the word bubble, but over
  // the scenery.
  JumpLetters({required this.option, required this.lipZ, this.delay = 0})
    : super(priority: 8);

  final JumpOption option;
  final double lipZ;

  /// Seconds before popping in, so the options appear one after another.
  final double delay;

  /// 1 = fully visible, 0 = gone.
  double opacity = 1;

  /// True once the letters have flown off toward the word.
  bool lettersTaken = false;

  /// Where the letters were last drawn (centre, in world coordinates) and
  /// how big, so flying letters can start from exactly there.
  ({Offset center, double fontSize})? labelSpot;

  /// The space the letters took up when last drawn (screen pixels), or
  /// null when hidden. Lets tests check nothing covers them.
  Rect? drawnRect;

  double _t = 0;
  TextPainter? _fill, _outline;

  @override
  void update(double dt) {
    super.update(dt);
    _t += dt;
    final d = lipZ - game.traveled;
    if (opacity <= 0 || d < 0.3) removeFromParent();
  }

  /// How far the letters bob up and down while floating, in pixels.
  static const double _bobSize = 5;

  /// The smallest the letters get, so they're readable from far away.
  double get _minFont => (game.size.x * 0.11).clamp(38.0, 64.0);

  @override
  void render(Canvas canvas) {
    final d = lipZ - game.traveled;
    final appear = ((_t - delay) / 0.35).clamp(0.0, 1.0);
    drawnRect = null;
    if (d <= 0.3 || opacity <= 0 || appear <= 0) return;

    // Where they'd be hovering above their jump...
    final hover = game.project(game.laneWorldX(option.lane), d);
    final hoverY = hover.y - (JumpSize.lipHeight + JumpSize.floatHeight) / d;
    // While waiting, spread across the lanes (not squeezed together by the
    // perspective), easing into place above the jump as it arrives.
    final spread = max(1 / d, 0.85);
    final x = game.size.x / 2 + game.laneWorldX(option.lane) * spread;
    _fill ??= _painter(outline: false);
    _outline ??= _painter(outline: true);
    // Big and readable, but never wider than the lane, so neighbouring
    // options don't bump into each other.
    final laneRoom = game.laneWidth * spread * 0.9;
    final widest = laneRoom / _fill!.width * JumpSize.fontSize;
    final fontSize = min(max(_minFont, JumpSize.fontSize / d), widest);

    // ...but never higher than the waiting line near the top of the
    // screen, which is always below the counters at the top.
    final halfHeight = _fill!.height * fontSize / JumpSize.fontSize / 2;
    final waitY =
        game.viewTop +
        max(
          game.size.y * GameSettings.lettersWaitAt,
          game.hudBottom + halfHeight + _bobSize + 4,
        );
    final waiting = hoverY < waitY;
    final bob = sin(_t * 2.6 + option.lane * 1.3) * _bobSize;
    final center = Offset(x, (waiting ? waitY : hoverY) + bob);
    labelSpot = (center: center, fontSize: fontSize);
    if (lettersTaken) return;
    final shown = fontSize / JumpSize.fontSize;
    drawnRect = Rect.fromCenter(
      center: center - Offset(0, game.viewTop),
      width: _fill!.width * shown,
      height: _fill!.height * shown,
    );

    final pop = _easeOutBack(appear);
    final alpha = opacity.clamp(0.0, 1.0);
    if (alpha < 1) {
      canvas.saveLayer(
        null,
        Paint()..color = Palette.ink.withValues(alpha: alpha),
      );
    }
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.scale(pop * fontSize / JumpSize.fontSize);

    // A soft glow behind, so the letters stand out against snow and sky.
    final w = _fill!.width, h = _fill!.height;
    final glow = 0.75 + 0.25 * sin(_t * 3 + option.lane);
    canvas.drawOval(
      Rect.fromCenter(center: Offset.zero, width: w + 50, height: h + 10),
      Paint()
        ..color = Palette.snowHighlight.withValues(alpha: 0.8 * glow)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18),
    );
    final offset = Offset(-w / 2, -h / 2);
    _outline!.paint(canvas, offset);
    _fill!.paint(canvas, offset);
    canvas.restore();
    if (alpha < 1) canvas.restore();
  }

  TextPainter _painter({required bool outline}) {
    return TextPainter(
      text: TextSpan(
        text: option.letters,
        style: TextStyle(
          fontSize: JumpSize.fontSize,
          fontWeight: FontWeight.w900,
          letterSpacing: 2,
          color: outline ? null : Palette.yellow,
          foreground: outline
              ? (Paint()
                  ..style = PaintingStyle.stroke
                  ..strokeWidth = 12
                  ..strokeJoin = StrokeJoin.round
                  ..color = Palette.ink)
              : null,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
  }

  static double _easeOutBack(double t) {
    const c1 = 1.70158, c3 = c1 + 1;
    final u = t - 1;
    return 1 + c3 * u * u * u + c1 * u * u;
  }
}

/// A snow fence across a lane that has no jump, with a red "CLOSED" flag.
/// Only used if a word ever has fewer than 3 options; the skier is never
/// allowed to take off here (see [JumpDirector]).
class SnowFence extends Component with HasGameReference<SkiGame> {
  SnowFence({required this.lane, required this.worldZ})
    : super(priority: -(worldZ * 10000).round());

  final int lane;

  /// World z of the fence (where the ramps' lips are).
  final double worldZ;

  TextPainter? _label;

  @override
  void update(double dt) {
    super.update(dt);
    if (game.yAtDepth(worldZ - game.traveled) > game.viewBottom + 120) {
      removeFromParent();
    }
  }

  @override
  void render(Canvas canvas) {
    final d = worldZ - game.traveled;
    if (d <= 0.15) return;
    final cx = game.laneWorldX(lane);
    final hw = game.laneWidth * 0.42;
    Offset at(double x, double up) {
      final p = game.project(x, d);
      return Offset(p.x, p.y - up / d);
    }

    // Wooden posts with orange mesh strung between them.
    const height = 46.0;
    const posts = 4;
    for (final band in [0.3, 0.55, 0.8]) {
      final a = at(cx - hw, height * band), b = at(cx + hw, height * band);
      canvas.drawLine(a, b, GameStyle.stroke(width: 9 / d));
      canvas.drawLine(
        a,
        b,
        GameStyle.stroke(color: Palette.orange, width: 6 / d),
      );
    }
    for (var i = 0; i < posts; i++) {
      final x = cx - hw + i * hw * 2 / (posts - 1);
      final post = Path()
        ..addRRect(
          RRect.fromRectAndRadius(
            Rect.fromPoints(
              at(x, height) - Offset(4 / d, 0),
              at(x, 0) + Offset(4 / d, 0),
            ),
            Radius.circular(3 / d),
          ),
        );
      GameStyle.shape(canvas, post, Palette.wood, scale: 1);
    }

    // A pole in the middle with a red "CLOSED" flag.
    final poleTop = at(cx, height + 46), poleBottom = at(cx, height);
    canvas.drawLine(poleTop, poleBottom, GameStyle.stroke(width: 7 / d));
    canvas.drawLine(
      poleTop,
      poleBottom,
      GameStyle.stroke(color: Palette.snowHighlight, width: 4 / d),
    );
    _label ??= TextPainter(
      text: const TextSpan(
        text: 'CLOSED',
        style: TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.w900,
          color: Palette.snowHighlight,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final scale = 1 / d;
    final w = (_label!.width + 16) * scale, h = (_label!.height + 8) * scale;
    final flag = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(poleTop.dx, poleTop.dy, w, h),
          Radius.circular(5 * scale),
        ),
      );
    GameStyle.shape(canvas, flag, Palette.red);
    canvas.save();
    canvas.translate(poleTop.dx + 8 * scale, poleTop.dy + 4 * scale);
    canvas.scale(scale);
    _label!.paint(canvas, Offset.zero);
    canvas.restore();
  }
}
