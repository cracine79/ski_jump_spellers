import 'dart:math';
import 'dart:ui';

import 'package:flame/components.dart';

import '../ski_game.dart';
import '../theme.dart';

/// Fireworks for the bonus jump: from the moment the trick is picked
/// until the results show. Rockets climb from the bottom of the screen
/// and burst into sparks high up, every half a second or so, and the
/// crowd keeps cheering until the skier crosses the finish line.
///
/// Positions are kept on the screen (0 = its top), so the fireworks stay
/// put while the camera pans during the jump.
class Fireworks extends Component with HasGameReference<SkiGame> {
  Fireworks({Random? random})
    : _random = random ?? Random(),
      super(priority: 12);

  final Random _random;
  final List<_Rocket> _rockets = [];
  final List<_Spark> _sparks = [];
  double _nextLaunch = 0;
  double _nextCheer = 0;
  double _sinceSound = 1;
  bool _stopped = false;

  /// Seconds between rockets, at the least and at the most.
  static const double launchGapMin = 0.3, launchGapMax = 0.6;

  /// Seconds between crowd cheers (about the length of the cheer).
  static const double cheerGap = 2.6;

  /// Seconds a rocket takes to climb.
  static const double climbTime = 0.55;

  static const _colors = [
    Palette.red,
    Palette.yellow,
    Palette.orange,
    Palette.sky,
    Palette.sunsetPink,
    Palette.pineLight,
    Palette.sunsetPurple,
    Palette.snowHighlight,
  ];

  /// How many rockets have burst (for tests).
  int bursts = 0;

  /// Rockets and sparks still in the air (for tests).
  int get flying => _rockets.length + _sparks.length;

  /// No more rockets: the ones in the air finish, then it's removed.
  void stop() => _stopped = true;

  double _rand(double a, double b) => a + _random.nextDouble() * (b - a);

  @override
  void update(double dt) {
    super.update(dt);
    // On the clock, not game time: they keep going while the skier
    // hangs in slow motion.
    _step(dt / max(game.timeScale, 0.05));
  }

  void _step(double dt) {
    if (game.stats.ended) _stopped = true;
    _sinceSound += dt;

    // The crowd goes wild, all the way to the finish line (which has its
    // own cheer).
    if (!_stopped && !game.finish.crossed) {
      _nextCheer -= dt;
      if (_nextCheer <= 0) {
        _nextCheer = cheerGap;
        game.wordFlow?.sounds.cheer();
      }
    }

    if (!_stopped) {
      _nextLaunch -= dt;
      if (_nextLaunch <= 0) {
        _nextLaunch = _rand(launchGapMin, launchGapMax);
        _launch();
        // Now and then, two at once.
        if (_random.nextDouble() < 0.3) _launch();
      }
    }

    for (final r in List.of(_rockets)) {
      r.t += dt;
      final p = (r.t / climbTime).clamp(0.0, 1.0);
      // Fast at first, slowing near the top.
      final eased = 1 - pow(1 - p, 2.2).toDouble();
      r.position = Offset.lerp(r.from, r.to, eased)!;
      r.trail.add(r.position);
      if (r.trail.length > 8) r.trail.removeAt(0);
      if (p >= 1) {
        _rockets.remove(r);
        _burst(r.to, r.color);
      }
    }

    for (final s in _sparks) {
      s.age += dt;
      s.velocity = s.velocity * exp(-dt * s.drag) + Offset(0, s.gravity * dt);
      s.position += s.velocity * dt;
    }
    _sparks.removeWhere((s) => s.age >= s.life);

    if (_stopped && _rockets.isEmpty && _sparks.isEmpty) removeFromParent();
  }

  void _launch() {
    final w = game.size.x, h = game.size.y;
    if (w == 0) return;
    final top = game.hudBottom + 40;
    final to = Offset(_rand(w * 0.1, w * 0.9), _rand(top, max(top, h * 0.45)));
    final from = Offset(to.dx + _rand(-w * 0.1, w * 0.1), h + 10);
    _rockets.add(
      _Rocket(from: from, to: to, color: _colors[_random.nextInt(7)]),
    );
    // The sound's whistle is about as long as the climb, so its pop
    // lands with the burst. (Not too many at once.)
    if (_sinceSound > 0.25) {
      _sinceSound = 0;
      game.wordFlow?.sounds.firework();
    }
  }

  void _burst(Offset at, Color color) {
    bursts++;
    final size = (game.size.x / 400).clamp(1.0, 2.2);
    final second = _colors[_random.nextInt(_colors.length)];
    // Three kinds: a round burst, a ring, or a drooping golden willow.
    final kind = _random.nextInt(3);
    final count = kind == 1 ? 36 : 54;
    for (var i = 0; i < count; i++) {
      final angle = 2 * pi * i / count + _rand(-0.08, 0.08);
      final speed = switch (kind) {
        1 => 280.0, // A ring: every spark the same speed.
        2 => _rand(110, 230),
        _ => _rand(90, 320),
      };
      _sparks.add(
        _Spark(
          position: at,
          velocity: Offset.fromDirection(angle, speed * size),
          color: kind == 2
              ? Palette.yellow
              : i.isEven
              ? color
              : second,
          life: kind == 2 ? _rand(1.4, 1.9) : _rand(0.9, 1.3),
          gravity: kind == 2 ? 90 : 60,
          drag: kind == 2 ? 1.6 : 2.4,
          radius: _rand(3.0, 4.6) * size,
        ),
      );
    }
  }

  @override
  void render(Canvas canvas) {
    canvas.save();
    canvas.translate(0, game.viewTop);
    final glow = Paint()
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);
    for (final r in _rockets) {
      for (final (i, p) in r.trail.indexed) {
        final a = (i + 1) / r.trail.length;
        canvas.drawCircle(
          p,
          2.6 * a,
          Paint()..color = Palette.yellow.withValues(alpha: a * 0.8),
        );
      }
      canvas.drawCircle(
        r.position,
        3.5,
        Paint()..color = Palette.snowHighlight,
      );
    }
    for (final s in _sparks) {
      final left = 1 - s.age / s.life;
      // Bright white at first, then their colour, fading at the end.
      final fade = min(1.0, left * 2.2);
      final color = s.age < 0.08
          ? Palette.snowHighlight
          : s.color.withValues(alpha: fade);
      canvas.drawCircle(
        s.position,
        s.radius * 2.2,
        glow..color = s.color.withValues(alpha: fade * 0.5),
      );
      canvas.drawCircle(s.position, s.radius, Paint()..color = color);
    }
    canvas.restore();
  }
}

class _Rocket {
  _Rocket({required this.from, required this.to, required this.color})
    : position = from;

  final Offset from, to;
  final Color color;
  Offset position;
  double t = 0;
  final List<Offset> trail = [];
}

class _Spark {
  _Spark({
    required this.position,
    required this.velocity,
    required this.color,
    required this.life,
    required this.gravity,
    required this.drag,
    required this.radius,
  });

  Offset position, velocity;
  final Color color;
  final double life, gravity, drag, radius;
  double age = 0;
}
