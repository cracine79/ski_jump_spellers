import 'dart:math';
import 'dart:ui' hide TextStyle;

import 'package:flame/components.dart';
import 'package:flutter/painting.dart' show TextPainter, TextSpan, TextStyle;

import '../ski_game.dart';
import '../theme.dart';

// The finish line at the end of a course: a checkered strip across the
// snow (FinishStripe) and a big arch over the run with a FINISH banner and
// a cheering crowd on each side (FinishArch). Both sit at the same world z.

/// The checkered line painted across the snow.
///
/// It's flat on the ground, so it lives in the scenery layer and is drawn
/// under everything else, like the groomed landing.
class FinishStripe extends Component with HasGameReference<SkiGame> {
  FinishStripe({required this.worldZ}) : super(priority: -(1 << 30) + 1);

  final double worldZ;

  @override
  void update(double dt) {
    super.update(dt);
    final d = worldZ - game.traveled;
    if (d < 0.1 || game.yAtDepth(d) > game.viewBottom + 30) removeFromParent();
  }

  @override
  void render(Canvas canvas) {
    final d0 = worldZ - game.traveled;
    if (d0 < 0.1 || d0 > game.farDepth + 0.5) return;
    final hw = game.pisteHalfWidth;
    const columns = 14, rows = 2;
    final rowDepth = game.pixelsToDepth(9);

    Offset at(double x, double d) => game.project(x, d).toOffset();

    for (var r = 0; r < rows; r++) {
      final near = d0 + r * rowDepth, far = near + rowDepth;
      for (var c = 0; c < columns; c++) {
        final x0 = -hw + 2 * hw * c / columns;
        final x1 = -hw + 2 * hw * (c + 1) / columns;
        canvas.drawPath(
          Path()..addPolygon([
            at(x0, near),
            at(x1, near),
            at(x1, far),
            at(x0, far),
          ], true),
          GameStyle.fill((r + c).isEven ? Palette.ink : Palette.snowHighlight),
        );
      }
    }
  }
}

/// The finish arch: two striped posts, a big red FINISH banner across the
/// top, and a crowd behind a little fence on each side, waving and hopping.
///
/// It's drawn in world pixels around the middle of the run at the arch's
/// foot, then scaled by 1 / depth, like everything else on the slope.
class FinishArch extends Component with HasGameReference<SkiGame> {
  FinishArch({required this.worldZ, this.champion = false, Random? random})
    : _random = random ?? Random(),
      super(priority: 9);

  final double worldZ;

  /// After the bonus jump: a gold banner saying CHAMPION!, twinkling
  /// stars, and a bigger, wilder crowd.
  final bool champion;
  final Random _random;

  /// The banner's words.
  String get title => champion ? 'CHAMPION!' : 'FINISH';

  /// Heights in world pixels (as seen at the skier).
  static const double postHeight = 190, bannerTop = 205, bannerBottom = 148;

  final List<_Spectator> _crowd = [];
  TextPainter? _textFill, _textOutline;

  int get _crowdPerSide => champion ? 9 : 6;
  double get _spacing => champion ? 18 : 25;

  /// How far ahead the arch is (1 = at the skier's feet).
  double get depth => worldZ - game.traveled;

  /// World x of the middle of the right-hand post.
  double get postX => game.pisteHalfWidth + 18;

  @override
  Future<void> onLoad() async {
    const colors = [
      Palette.sky,
      Palette.pine,
      Palette.sunsetPurple,
      Palette.orange,
      Palette.sunsetPink,
      Palette.skyDeep,
      Palette.red,
    ];
    for (final side in [-1, 1]) {
      for (var i = 0; i < _crowdPerSide; i++) {
        _crowd.add(
          _Spectator(
            side: side,
            out: 36 + i * _spacing + _random.nextDouble() * 8,
            height: 0.85 + _random.nextDouble() * 0.35,
            body: colors[_random.nextInt(colors.length)],
            hat: colors[_random.nextInt(colors.length)],
            phase: _random.nextDouble() * 2 * pi,
          ),
        );
      }
    }
  }

  @override
  void update(double dt) {
    super.update(dt);
    final d = depth;
    // Gone once even the top of the banner has slid off the bottom.
    if (d < 0.15 || game.yAtDepth(d) - bannerTop / d > game.viewBottom + 10) {
      removeFromParent();
      return;
    }
    // Behind the skier while it's ahead of them; in front once they've
    // gone under it, so they look like they ski through.
    final wanted = d > 1 ? 9 : 14;
    if (priority != wanted) priority = wanted;
  }

  @override
  void render(Canvas canvas) {
    final d = depth;
    if (d < 0.15 || d > game.farDepth + 1) return;
    final foot = game.project(0, d);
    final scale = 1 / d;
    canvas.save();
    canvas.translate(foot.x, foot.y);
    canvas.scale(scale);
    for (final side in [-1, 1]) {
      _paintCrowd(canvas, scale, side);
      _paintPost(canvas, scale, side * postX);
    }
    _paintBanner(canvas, scale);
    canvas.restore();
  }

  void _paintPost(Canvas canvas, double scale, double x) {
    canvas.drawOval(
      Rect.fromCenter(center: Offset(x, 0), width: 40, height: 12),
      GameStyle.fill(Palette.snowShadow),
    );
    final post = RRect.fromRectAndRadius(
      Rect.fromLTWH(x - 10, -postHeight, 20, postHeight),
      const Radius.circular(8),
    );
    canvas.drawRRect(post, GameStyle.fill(Palette.yellow));
    // Candy stripes.
    canvas.save();
    canvas.clipRRect(post);
    for (var y = -postHeight; y < 20; y += 34) {
      canvas.drawPath(
        Path()..addPolygon([
          Offset(x - 12, y + 14),
          Offset(x + 12, y),
          Offset(x + 12, y + 14),
          Offset(x - 12, y + 28),
        ], true),
        GameStyle.fill(Palette.red),
      );
    }
    canvas.restore();
    canvas.drawRRect(post, GameStyle.stroke(scale: scale));
    GameStyle.circle(
      canvas,
      Offset(x, -bannerTop - 6),
      11,
      Palette.orange,
      scale: scale,
    );
  }

  void _paintBanner(Canvas canvas, double scale) {
    final half = postX + 6;
    final banner = RRect.fromRectAndRadius(
      Rect.fromLTRB(-half, -bannerTop, half, -bannerBottom),
      const Radius.circular(14),
    );
    canvas.drawRRect(
      banner,
      GameStyle.fill(champion ? Palette.yellow : Palette.red),
    );

    // A checkered strip along the bottom edge.
    canvas.save();
    canvas.clipRRect(banner);
    const square = 8.0;
    for (var row = 0; row < 2; row++) {
      final y = -bannerBottom - square * (2 - row);
      var col = 0;
      for (var x = -half; x < half; x += square, col++) {
        canvas.drawRect(
          Rect.fromLTWH(x, y, square, square),
          GameStyle.fill(
            (row + col).isEven ? Palette.ink : Palette.snowHighlight,
          ),
        );
      }
    }
    canvas.restore();
    canvas.drawRRect(banner, GameStyle.stroke(scale: scale));

    // FINISH in big outlined letters, shrunk if the banner is narrow.
    _textFill ??= _text(outline: false);
    _textOutline ??= _text(outline: true);
    final room = half * 2 - 70;
    final fit = min(1.0, room / _textFill!.width);
    final middle = (-bannerTop - bannerBottom - square * 2) / 2;
    canvas.save();
    canvas.translate(0, middle);
    canvas.scale(fit);
    final offset = Offset(-_textFill!.width / 2, -_textFill!.height / 2);
    _textOutline!.paint(canvas, offset);
    _textFill!.paint(canvas, offset);
    canvas.restore();

    // A star at each end (red on the gold banner).
    for (final side in [-1, 1]) {
      _paintStar(canvas, scale, Offset(side * (half - 22), middle));
    }
    if (champion) _paintTwinkles(canvas, scale, half);
  }

  /// Little white sparkles twinkling around the champion's banner.
  void _paintTwinkles(Canvas canvas, double scale, double half) {
    final t = game.time;
    for (var i = 0; i < 10; i++) {
      final along = (i * 0.618) % 1;
      final x = -half + along * half * 2;
      final y = i.isEven ? -bannerTop - 10.0 : -bannerBottom + 8.0;
      final glint = max(0.0, sin(t * 6 + i * 1.7));
      if (glint < 0.05) continue;
      final r = 7 * glint;
      final paint = Paint()
        ..color = Palette.snowHighlight
        ..strokeWidth = 2.2
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(Offset(x - r, y), Offset(x + r, y), paint);
      canvas.drawLine(Offset(x, y - r), Offset(x, y + r), paint);
      GameStyle.circle(
        canvas,
        Offset(x, y),
        2.4 * glint,
        Palette.yellow,
        scale: scale,
      );
    }
  }

  void _paintStar(Canvas canvas, double scale, Offset center) {
    final points = [
      for (var i = 0; i < 10; i++)
        center +
            Offset.fromDirection(-pi / 2 + i * pi / 5, i.isEven ? 12 : 5.5),
    ];
    GameStyle.shape(
      canvas,
      GameStyle.roundedPolygon(points, 1.5),
      champion ? Palette.red : Palette.yellow,
      scale: scale,
    );
  }

  void _paintCrowd(Canvas canvas, double scale, int side) {
    // People first (back to front), then the fence in front of them.
    for (final person in _crowd.where((p) => p.side == side)) {
      _paintSpectator(canvas, scale, person);
    }
    final from = postX + 22, to = postX + 36 + _crowdPerSide * _spacing + 6;
    for (var x = from; x <= to; x += 30) {
      GameStyle.roundRect(
        canvas,
        Rect.fromLTWH(side * x - 3, -30, 6, 30),
        3,
        Palette.wood,
        scale: scale,
      );
    }
    GameStyle.roundRect(
      canvas,
      Rect.fromLTRB(
        min(side * from, side * to),
        -26,
        max(side * from, side * to),
        -18,
      ),
      4,
      Palette.wood,
      scale: scale,
    );
  }

  void _paintSpectator(Canvas canvas, double scale, _Spectator p) {
    final t = game.time;
    // Everyone hops and waves, each to their own beat (wildly, for a
    // champion).
    final hop =
        (sin(t * (champion ? 10 : 7) + p.phase)).abs() * (champion ? 11 : 6);
    final x = p.side * (postX + p.out);
    final h = p.height;
    final feet = -14.0 - hop;

    canvas.save();
    canvas.translate(x, feet);
    canvas.scale(h);
    // Arms up, waving side to side.
    final wave = sin(t * (champion ? 13 : 9) + p.phase) * 0.35;
    for (final arm in [-1, 1]) {
      final shoulder = Offset(arm * 7.0, -24);
      final hand =
          shoulder + Offset.fromDirection(-pi / 2 + arm * (0.55 + wave), 17);
      canvas.drawLine(
        shoulder,
        hand,
        GameStyle.stroke(scale: scale * h, color: p.body, width: 6),
      );
      GameStyle.circle(canvas, hand, 3.6, Palette.yellow, scale: scale * h);
    }
    // Body, head and a bobble hat.
    GameStyle.roundRect(
      canvas,
      const Rect.fromLTWH(-9, -30, 18, 30),
      8,
      p.body,
      scale: scale * h,
    );
    GameStyle.circle(
      canvas,
      const Offset(0, -38),
      8.5,
      Palette.sunsetPeach,
      scale: scale * h,
    );
    canvas.drawCircle(const Offset(-4, -36), 1.4, GameStyle.fill(Palette.ink));
    canvas.drawCircle(const Offset(4, -36), 1.4, GameStyle.fill(Palette.ink));
    canvas.drawArc(
      const Rect.fromLTWH(-3.5, -36, 7, 5),
      0.2,
      pi - 0.4,
      false,
      GameStyle.stroke(scale: scale * h, width: 1.8),
    );
    final hat = Path()
      ..addArc(const Rect.fromLTWH(-9, -49, 18, 16), pi, pi)
      ..close();
    GameStyle.shape(canvas, hat, p.hat, scale: scale * h);
    GameStyle.circle(
      canvas,
      const Offset(0, -50),
      3.2,
      Palette.snowHighlight,
      scale: scale * h,
    );
    canvas.restore();
  }

  TextPainter _text({required bool outline}) {
    const size = 40.0;
    return TextPainter(
      text: TextSpan(
        text: title,
        style: TextStyle(
          fontSize: size,
          fontWeight: FontWeight.w900,
          letterSpacing: 2,
          color: outline
              ? null
              : champion
              ? Palette.snowHighlight
              : Palette.yellow,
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
}

/// One person in the crowd.
class _Spectator {
  const _Spectator({
    required this.side,
    required this.out,
    required this.height,
    required this.body,
    required this.hat,
    required this.phase,
  });

  /// -1 = left of the run, 1 = right.
  final int side;

  /// How far out from the post they stand, in world pixels.
  final double out;

  /// Their size (1 = normal).
  final double height;

  final Color body, hat;

  /// Where they are in their hop-and-wave, so they don't all move together.
  final double phase;
}
