import 'dart:ui';

import 'package:flame/components.dart';

import '../ski_game.dart';
import '../../logic/themes.dart';

/// The trail the player's skis leave in the snow: two grooves, each a
/// lavender shadow line with a thin white ridge beside it.
///
/// Each point is stored as a spot on the slope (world x and world z) and
/// drawn in perspective, so the trail curves with every lane change and
/// sway, and slides away down the screen.
class SkiTracks extends Component with HasGameReference<SkiGame> {
  SkiTracks() : super(priority: -5);

  /// (world x of the middle of the skis, world z, half the ski gap in world
  /// px). A null marks a gap where the skis left the snow.
  final List<(double, double, double)?> _points = [];

  static final _groove = Paint()
    ..color = Scene.snowShadow
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  static final _ridge = Paint()
    ..color = Scene.snowHighlight
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  @override
  void update(double dt) {
    super.update(dt);
    final skier = game.skier;
    if (!skier.isPlaced) return;

    // Forget points that have gone off the bottom of the screen.
    final nearZ = game.traveled + game.nearDepth - 0.02;
    while (_points.isNotEmpty &&
        (_points.first == null || _points.first!.$2 < nearZ)) {
      _points.removeAt(0);
    }

    // No tracks while in the air: leave a gap.
    if (skier.inAir) {
      if (_points.isNotEmpty && _points.last != null) _points.add(null);
      return;
    }

    // Record where the ski tails are, converted to a spot on the slope.
    final tail = skier.skiTail;
    final d = game.depthAtY(tail.y);
    final worldX = (tail.x - game.size.x / 2) * d;
    _points.add((worldX, game.traveled + d, skier.skiGap * d));
  }

  @override
  void render(Canvas canvas) {
    if (_points.length < 2) return;
    final width = game.skier.gridScale * 4;
    for (final side in [-1.0, 1.0]) {
      final groove = Path(), ridge = Path();
      var first = true;
      for (final point in _points) {
        if (point == null) {
          first = true; // Start a new stretch after the gap.
          continue;
        }
        final (x, z, gap) = point;
        final d = z - game.traveled;
        final p = game.project(x + side * gap, d);
        final r = p + Vector2(width * 0.55 / d, 0);
        if (first) {
          groove.moveTo(p.x, p.y);
          ridge.moveTo(r.x, r.y);
          first = false;
        } else {
          groove.lineTo(p.x, p.y);
          ridge.lineTo(r.x, r.y);
        }
      }
      canvas.drawPath(groove, _groove..strokeWidth = width);
      canvas.drawPath(ridge, _ridge..strokeWidth = width * 0.35);
    }
  }
}
