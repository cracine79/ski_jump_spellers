import 'dart:math';
import 'dart:ui';

import 'package:flame/components.dart';

import '../ski_game.dart';
import '../../logic/themes.dart';

/// Falling snowflakes. The game uses two layers for depth:
///  - [Snowfall.back]: lots of small, slow flakes behind the trees and skier
///  - [Snowfall.front]: a few big, soft, fast flakes in front of everything
///
/// Because we're skiing downhill, flakes also rush down the screen with
/// the slope, the near ones faster, which adds to the feeling of speed.
class Snowfall extends Component with HasGameReference<SkiGame> {
  Snowfall.back()
    : _count = 55,
      _minSize = 1.2,
      _maxSize = 2.4,
      _fall = 35,
      _rush = 0.25,
      _alpha = 0.85,
      _blur = 0,
      super(priority: -1);

  Snowfall.front()
    : _count = 14,
      _minSize = 3.5,
      _maxSize = 6,
      _fall = 70,
      _rush = 0.9,
      _alpha = 0.75,
      _blur = 1.6,
      super(priority: 20);

  final int _count;
  final double _minSize, _maxSize;

  /// How fast flakes fall on their own (px/s).
  final double _fall;

  /// How much of the slope's speed this layer picks up.
  final double _rush;
  final double _alpha;
  final double _blur;

  final Random _random = Random();
  final List<_Flake> _flakes = [];
  late final Paint _paint = Paint()
    ..color = Scene.snowHighlight.withValues(alpha: _alpha)
    ..maskFilter = _blur > 0 ? MaskFilter.blur(BlurStyle.normal, _blur) : null;
  late final Paint _edge = Paint()
    ..color = Scene.snowShadow.withValues(alpha: _alpha * 0.8)
    ..maskFilter = _blur > 0 ? MaskFilter.blur(BlurStyle.normal, _blur) : null;

  @override
  void onGameResize(Vector2 size) {
    super.onGameResize(size);
    if (_flakes.isEmpty) {
      for (var i = 0; i < _count; i++) {
        _flakes.add(
          _Flake(
            x: _random.nextDouble() * size.x,
            y: _random.nextDouble() * size.y,
            size: _minSize + _random.nextDouble() * (_maxSize - _minSize),
            phase: _random.nextDouble() * pi * 2,
          ),
        );
      }
    }
  }

  @override
  void update(double dt) {
    super.update(dt);
    final w = game.size.x, h = game.size.y;
    final speed = _fall + game.scrollSpeed * _rush;
    for (final f in _flakes) {
      // Bigger flakes in a layer fall a bit faster.
      f.y += speed * (0.7 + f.size / _maxSize * 0.5) * dt;
      // Gentle side-to-side drift.
      f.x += sin(game.time * 1.3 + f.phase) * 18 * dt;
      if (f.y > h + 10) {
        f.y = -10;
        f.x = _random.nextDouble() * w;
      }
      if (f.x < -10) f.x += w + 20;
      if (f.x > w + 10) f.x -= w + 20;
    }
  }

  @override
  void render(Canvas canvas) {
    // Flakes belong to the screen, not the slope: undo the camera pan.
    canvas.translate(0, game.cameraPan);
    for (final f in _flakes) {
      final c = Offset(f.x, f.y);
      // A lavender rim under each flake keeps it visible against snow.
      canvas.drawCircle(c + Offset(0, f.size * 0.25), f.size, _edge);
      canvas.drawCircle(c, f.size, _paint);
    }
  }
}

class _Flake {
  _Flake({
    required this.x,
    required this.y,
    required this.size,
    required this.phase,
  });
  double x;
  double y;
  final double size;
  final double phase;
}
