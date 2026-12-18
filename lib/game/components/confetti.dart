import 'dart:math';
import 'dart:ui';

import 'package:flame/components.dart';

import '../ski_game.dart';
import '../theme.dart';

/// A celebration of paper confetti: a burst from each of the given
/// [bursts] points, then a shower drifting down from the top of the
/// screen for [showerTime] seconds.
///
/// Each piece is a little rounded rectangle that tumbles (it gets thinner
/// and wider as it flips over) and flutters from side to side as it falls.
class Confetti extends Component with HasGameReference<SkiGame> {
  Confetti({
    required this.bursts,
    this.perBurst = 60,
    this.showerTime = 2.2,
    Random? random,
  }) : _random = random ?? Random(),
       super(priority: 19);

  /// Screen points to burst from.
  final List<Offset> bursts;

  /// Pieces in each burst.
  final int perBurst;

  /// Seconds of confetti drifting down from the top of the screen.
  final double showerTime;

  final Random _random;
  final List<_Piece> _pieces = [];
  double _t = 0;
  double _showerDebt = 0;
  bool _burst = false;

  static const _colors = [
    Palette.red,
    Palette.yellow,
    Palette.orange,
    Palette.sky,
    Palette.sunsetPink,
    Palette.pineLight,
    Palette.sunsetPurple,
  ];

  /// Pieces still flying (handy for tests).
  int get pieceCount => _pieces.length;

  double _rand(double a, double b) => a + _random.nextDouble() * (b - a);

  _Piece _piece(Offset at, Offset velocity) => _Piece(
    position: at,
    velocity: velocity,
    color: _colors[_random.nextInt(_colors.length)],
    width: _rand(6, 11),
    height: _rand(9, 15),
    angle: _rand(0, 2 * pi),
    spin: _rand(-6, 6),
    flip: _rand(0, 2 * pi),
    flipSpeed: _rand(5, 11),
    flutter: _rand(0, 2 * pi),
  );

  @override
  void update(double dt) {
    super.update(dt);
    _t += dt;

    // The big bang: pieces shoot up and out from each burst point.
    if (!_burst) {
      _burst = true;
      for (final at in bursts) {
        for (var i = 0; i < perBurst; i++) {
          final direction = -pi / 2 + _rand(-1.1, 1.1);
          _pieces.add(
            _piece(at, Offset.fromDirection(direction, _rand(250, 650))),
          );
        }
      }
    }

    // The shower: about 45 pieces a second from just above the screen.
    if (_t < showerTime) {
      _showerDebt += dt * 45;
      while (_showerDebt >= 1) {
        _showerDebt -= 1;
        _pieces.add(
          _piece(
            Offset(_rand(0, game.size.x), game.viewTop - 20),
            Offset(_rand(-40, 40), _rand(40, 120)),
          ),
        );
      }
    }

    for (final p in _pieces) {
      // Gravity pulls down; air slows the pieces until they drift.
      p.velocity = p.velocity * exp(-dt * 2.2) + Offset(0, 520 * dt);
      p.flutter += dt * 4;
      p.position += p.velocity * dt + Offset(sin(p.flutter) * 40 * dt, 0);
      p.angle += p.spin * dt;
      p.flip += p.flipSpeed * dt;
    }
    _pieces.removeWhere((p) => p.position.dy > game.viewBottom + 30);
    if (_pieces.isEmpty && _t >= showerTime) removeFromParent();
  }

  @override
  void render(Canvas canvas) {
    for (final p in _pieces) {
      canvas.save();
      canvas.translate(p.position.dx, p.position.dy);
      canvas.rotate(p.angle);
      // Flipping over: the piece looks thinner as it turns edge-on.
      canvas.scale(max(0.15, cos(p.flip).abs()), 1);
      final rect = RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset.zero, width: p.width, height: p.height),
        const Radius.circular(2.5),
      );
      canvas.drawRRect(rect, GameStyle.fill(p.color));
      canvas.drawRRect(rect, GameStyle.stroke(width: 1.5));
      canvas.restore();
    }
  }
}

class _Piece {
  _Piece({
    required this.position,
    required this.velocity,
    required this.color,
    required this.width,
    required this.height,
    required this.angle,
    required this.spin,
    required this.flip,
    required this.flipSpeed,
    required this.flutter,
  });

  Offset position, velocity;
  final Color color;
  final double width, height;
  double angle, flip, flutter;
  final double spin, flipSpeed;
}
