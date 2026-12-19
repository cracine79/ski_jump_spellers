import 'dart:math';
import 'dart:ui';

import 'package:flame/components.dart';

import '../ski_game.dart';
import '../../logic/themes.dart';

/// Little puffs of snow kicked up by the skis.
///
/// Skiing straight, a few small puffs pop out behind the ski tails. When
/// carving a turn, the skis dig in and throw a fan of snow to the outside
/// of the turn (turning left sprays snow to the right).
class SnowSpray extends Component with HasGameReference<SkiGame> {
  SnowSpray() : super(priority: 9);

  final Random _random = Random();
  final List<_Puff> _puffs = [];
  double _toEmit = 0;

  final Paint _snow = Paint();
  final Paint _rim = Paint();

  double _rand(double min, double max) =>
      min + _random.nextDouble() * (max - min);

  @override
  void update(double dt) {
    super.update(dt);
    final skier = game.skier;
    if (!skier.isPlaced) return;

    // More puffs the harder we turn (none while in the air or tumbling).
    if (!skier.inAir && !skier.isWipingOut) {
      final carving = skier.turn.abs();
      _toEmit += (14 + 170 * carving) * dt;
      while (_toEmit >= 1) {
        _toEmit -= 1;
        _emit(carving);
      }
    }

    // Puffs drift with the snow, slow down, then fade away.
    final drag = exp(-dt * 4);
    for (final p in _puffs) {
      p.age += dt;
      p.x += p.vx * dt;
      p.y += (p.vy + game.scrollSpeed * 0.8) * dt;
      p.vx *= drag;
      p.vy *= drag;
    }
    _puffs.removeWhere((p) => p.age >= p.life);
  }

  /// A burst of snow in every direction from [at]: a landing or a crash.
  /// [power] scales how far and how big the puffs fly.
  void burst(Vector2 at, {int count = 20, double power = 1}) {
    final s = game.skier.gridScale;
    for (var i = 0; i < count; i++) {
      final a = _random.nextDouble() * pi * 2;
      final speed = _rand(60, 260) * power;
      _puffs.add(
        _Puff(
          x: at.x + _rand(-12, 12) * s,
          y: at.y - _rand(0, 30) * s,
          vx: cos(a) * speed,
          vy: sin(a) * speed * 0.6 - 60 * power,
          size: _rand(3, 7) * s * (0.7 + power * 0.3),
          life: _rand(0.45, 0.9),
        ),
      );
    }
  }

  void _emit(double carving) {
    final skier = game.skier;
    final s = skier.gridScale;
    final tail = skier.skiTail;

    if (_random.nextDouble() < carving) {
      // Carving: a spray off the outside edge of the skis.
      final outside = -skier.turn.sign;
      _puffs.add(
        _Puff(
          x: tail.x + outside * (skier.skiGap + _rand(2, 6) * s),
          y: tail.y - _rand(0, 30) * s,
          vx: outside * _rand(80, 220) * (0.5 + carving),
          vy: _rand(-30, 40),
          size: _rand(3, 6) * s,
          life: _rand(0.35, 0.7),
        ),
      );
    } else {
      // Gliding: small puffs from the ski tails.
      final ski = _random.nextBool() ? -1 : 1;
      _puffs.add(
        _Puff(
          x: tail.x + ski * skier.skiGap + _rand(-2, 2) * s,
          y: tail.y - _rand(0, 4) * s,
          vx: ski * _rand(5, 35),
          vy: _rand(10, 40),
          size: _rand(2, 3.5) * s,
          life: _rand(0.3, 0.55),
        ),
      );
    }
  }

  @override
  void render(Canvas canvas) {
    for (final p in _puffs) {
      final t = p.age / p.life;
      final r = p.size * (0.7 + t * 0.8); // Puffs spread out as they fade.
      final alpha = (1 - t) * 0.95;
      final c = Offset(p.x, p.y);
      canvas.drawCircle(
        c + Offset(0, r * 0.3),
        r,
        _rim..color = Scene.snowShadow.withValues(alpha: alpha),
      );
      canvas.drawCircle(
        c,
        r,
        _snow..color = Scene.snowHighlight.withValues(alpha: alpha),
      );
    }
  }
}

class _Puff {
  _Puff({
    required this.x,
    required this.y,
    required this.vx,
    required this.vy,
    required this.size,
    required this.life,
  });

  double x, y, vx, vy;
  final double size;
  final double life;
  double age = 0;
}
