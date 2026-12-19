import 'dart:math';
import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;

import '../../logic/snowflake_planner.dart';
import '../debug_tweaks.dart';
import '../game_settings.dart';
import '../jump_director.dart';
import '../ski_game.dart';
import '../theme.dart';
import 'snowflake_art.dart';

/// The snowflakes to collect on the slope.
///
/// [SnowflakePlanner] decides where they go; this places them, draws them
/// spinning and twinkling, and picks them up when the skier gets close:
/// a chime (higher for each one in a row), a sparkle, and the snowflake
/// flies up into the counter.
///
/// While jumps are coming, it tells the planner which lane is the right
/// answer, so no line ends in it or points at it, and keeps the runway in
/// front of the jumps clear.
class SnowflakeField extends Component with HasGameReference<SkiGame> {
  // Above the scenery (snowflakes never share a spot with it), below the
  // skier and the snow spray.
  SnowflakeField({Random? random})
    : _random = random ?? Random(),
      planner = SnowflakePlanner(random: random),
      super(priority: 5);

  final Random _random;
  final SnowflakePlanner planner;
  final List<_Flake> _flakes = [];

  JumpZone? _zone;
  double? _zoneBaseZ;
  bool _started = false;

  /// Snowflakes picked up in a row (for the chime's pitch).
  int _chain = 0;
  double _sinceLastPickup = 0;

  /// A pause this long (seconds) between pickups starts the chime from
  /// the bottom again.
  static const double chainTimeout = 2.5;

  /// Snowflakes on the slope, waiting to be picked up (for tests).
  List<FlakeSpot> get waiting => [for (final f in _flakes) f.spot];

  /// The jumps the planner is keeping fair for, if any (for tests).
  JumpZone? get zone => _zone;

  /// Puts a snowflake at [lane] and world z [z], for tests.
  @visibleForTesting
  void addForTest({required double lane, required double z}) => _flakes.add(
    _Flake(FlakeSpot(lane: lane, z: z, line: -1 - _flakes.length)),
  );

  /// World x of [spot]'s lane (fractional while curving).
  double worldX(FlakeSpot spot) => (spot.lane - 1) * game.laneWidth;

  /// The size of a snowflake at the skier: about 36% of a lane wide.
  double get _radius => game.laneWidth * 0.18;

  @override
  void update(double dt) {
    super.update(dt);
    if (game.size.x == 0) return;
    _sinceLastPickup += dt;
    if (_sinceLastPickup > chainTimeout) _chain = 0;

    // The first snowflakes start a little way up the screen.
    if (!_started) {
      _started = true;
      planner.restartAt(game.traveled + 1.35);
    }
    _followJumps();

    // Plan just beyond the top of the screen (none once the finish line
    // is coming or the run is over).
    if (!game.finish.started && !game.stats.ended) {
      final spots = planner.planUntil(
        game.traveled + game.farDepth + 0.3,
        frequency: DebugTweaks.snowflakeFrequency.value,
        lineLength: DebugTweaks.snowflakeLineLength.value,
        zone: _zone,
      );
      // Leave out any line that would run into an obstacle.
      final blocked = {
        for (final s in spots)
          if (_nearObstacle(s)) s.line,
      };
      _flakes.addAll([
        for (final s in spots)
          if (!blocked.contains(s.line)) _Flake(s),
      ]);
    }

    // Pick up the ones the skier reaches; forget the ones gone by.
    final reach =
        DebugTweaks.snowflakePickupRadius.value / 100 * game.laneWidth;
    for (final flake in List.of(_flakes)) {
      final d = flake.spot.z - game.traveled;
      if (!flake.judged && d <= 1) {
        flake.judged = true;
        if (!game.stats.ended) game.stats.offerSnowflake();
        final x = game.screenX(worldX(flake.spot), 1);
        if ((x - game.skier.x).abs() <= reach && !game.stats.ended) {
          _pickUp(flake, d);
          continue;
        }
        _chain = 0; // Missed one: the next chime starts low again.
        if (!game.stats.ended) game.stats.missSnowflake();
      }
      if (d < game.nearDepth - 0.05) _flakes.remove(flake);
    }
  }

  /// Whether [spot] is in the same lane as an obstacle, close to it.
  bool _nearObstacle(FlakeSpot spot) {
    if (!game.obstacles.isMounted) return false;
    for (final o in game.obstacles.waiting) {
      if ((o.z - spot.z).abs() < 0.14 && (o.lane - spot.lane).abs() < 0.75) {
        return true;
      }
    }
    return false;
  }

  /// Keeps the planner up to date with the jumps ahead.
  void _followJumps() {
    final jumps = game.jumps;
    final active =
        jumps.round != null &&
        jumps.baseZ != null &&
        (jumps.stage == JumpStage.approaching ||
            jumps.stage == JumpStage.onRamp ||
            jumps.stage == JumpStage.airborne);

    if (active && _zoneBaseZ != jumps.baseZ) {
      // New jumps: no lines toward the right answer, and a clear runway.
      final correct = jumps.round!.options.firstWhere((o) => o.isCorrect);
      _zoneBaseZ = jumps.baseZ;
      _zone = JumpZone(
        correctLane: correct.lane,
        runwayStart: jumps.baseZ! - GameSettings.snowflakeRunway,
        slack: _random.nextDouble() * 0.2,
      );
      // Snowflakes not on screen yet were planned before we knew the
      // answer: clear them away and plan again, fairly. Lines already on
      // screen stay (popping them away would look odd).
      final far = game.traveled + game.farDepth;
      final onScreen = {
        for (final f in _flakes)
          if (f.spot.z <= far) f.spot.line,
      };
      _flakes.removeWhere(
        (f) => !onScreen.contains(f.spot.line) || f.spot.z > _zone!.lastFlakeZ,
      );
      final lastZ = _flakes.fold(far, (z, f) => max(z, f.spot.z));
      planner.restartAt(lastZ + planner.spacing * 3);
    } else if (!active && _zone != null) {
      // Landed: back to normal, starting just out of sight.
      _zone = null;
      _zoneBaseZ = null;
      planner.restartAt(game.traveled + game.farDepth + 0.05);
    }
  }

  void _pickUp(_Flake flake, double d) {
    _flakes.remove(flake);
    collectAt(_drawSpot(flake, d));
  }

  /// A snowflake picked up at [at] (world coordinates): counted, a chime
  /// (higher for each one in a row), a sparkle, and it flies to the
  /// counter. Also used for snowflakes knocked loose by an obstacle.
  void collectAt(Offset at) {
    game.stats.earnSnowflakes(1);
    // Each snowflake adds a pinch of speed.
    game.stats.nudgePace(DebugTweaks.snowflakeSpeedUpThousandths.value / 1000);
    game.wordFlow?.sounds.chime(_chain);
    _chain++;
    _sinceLastPickup = 0;
    game.world.add(SparkleBurst(at: at, size: _radius * 0.7));
    game.world.add(FlyingSnowflake(from: at, startRadius: _radius));
  }

  /// Bonus snowflakes for a right jump: [count] of them burst out from
  /// [from] (world coordinates) and fly one by one into the counter.
  void bonusBurst(int count, Offset from) {
    game.world.add(SparkleBurst(at: from, size: _radius * 1.2, count: 12));
    for (var i = 0; i < count; i++) {
      final a = i / count * 2 * pi + _random.nextDouble() * 0.3;
      final spread = _radius * (2.2 + _random.nextDouble() * 1.4);
      game.world.add(
        FlyingSnowflake(
          from: from,
          startRadius: _radius * 0.8,
          burst: Offset(cos(a), sin(a)) * spread,
          delay: i * 0.06,
          duration: 0.85,
        ),
      );
    }
  }

  /// Where a snowflake is drawn: floating a little above the snow.
  Offset _drawSpot(_Flake flake, double d) {
    final p = game.project(worldX(flake.spot), d);
    final r = _radius / d;
    final bob = sin(game.time * 3 + flake.spot.line) * r * 0.12;
    return Offset(p.x, p.y - r * 1.1 + bob);
  }

  @override
  void render(Canvas canvas) {
    final near = game.nearDepth - 0.05, far = game.farDepth + 0.05;
    final shown = [
      for (final f in _flakes)
        if (f.spot.z - game.traveled > near && f.spot.z - game.traveled < far)
          f,
    ]..sort((a, b) => b.spot.z.compareTo(a.spot.z)); // Far ones first.

    for (final flake in shown) {
      final d = flake.spot.z - game.traveled;
      if (d <= 0.05) continue;
      final r = _radius / d;
      final ground = game.project(worldX(flake.spot), d);
      // A soft shadow on the snow underneath.
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(ground.x, ground.y),
          width: r * 1.5,
          height: r * 0.4,
        ),
        Paint()..color = Palette.snowShadow.withValues(alpha: 0.7),
      );
      // Spinning gently, with a twinkle now and then (each one at its
      // own moment).
      final wave = (sin(game.time * 3.5 + flake.spot.z * 37) + 1) / 2;
      paintSnowflake(
        canvas,
        _drawSpot(flake, d),
        r,
        angle: game.time * 1.1 + flake.spot.z * 10,
        twinkle: pow(wave, 6).toDouble(),
      );
    }
  }
}

class _Flake {
  _Flake(this.spot);

  final FlakeSpot spot;

  /// True once it has reached the skier (picked up or missed).
  bool judged = false;
}

/// A snowflake flying up into the counter at the top right. When it
/// arrives, the counter goes up by one.
///
/// Times are real seconds, so slow motion doesn't hold them up.
class FlyingSnowflake extends Component with HasGameReference<SkiGame> {
  FlyingSnowflake({
    required this.from,
    required this.startRadius,
    this.burst = Offset.zero,
    this.delay = 0,
    this.duration = 0.65,
  }) : super(priority: 19);

  /// Where it starts (world coordinates).
  final Offset from;
  final double startRadius;

  /// For bonus bursts: first it pops out this far from [from].
  final Offset burst;

  /// Seconds before it sets off.
  final double delay;

  /// Seconds to reach the counter.
  final double duration;

  double _t = 0;

  /// 0 at the start, 1 on arrival.
  double get _progress => ((_t - delay) / duration).clamp(0.0, 1.0);

  @override
  void update(double dt) {
    super.update(dt);
    _t += dt / max(game.timeScale, 0.05);
    if (_progress >= 1) {
      game.stats.snowflakesArrived(1);
      removeFromParent();
    }
  }

  @override
  void render(Canvas canvas) {
    final u = _progress;
    // The counter's snowflake on screen, in world coordinates.
    final target =
        (game.snowflakeTarget ?? Offset(game.size.x - 40, 40)) +
        Offset(0, game.viewTop);

    // Bursts pop outward first (all together), then fly off one by one.
    final popped = burst * _easeOut(min(1, _t / 0.2));
    final start = from + popped;
    final fly = u * u * (3 - 2 * u); // Slow, fast, slow.
    // A curved path, swooping up before heading to the counter.
    final control = Offset(
      lerpDouble(start.dx, target.dx, 0.25)!,
      min(start.dy, target.dy) - 60,
    );
    final a = Offset.lerp(start, control, fly)!;
    final b = Offset.lerp(control, target, fly)!;
    final at = Offset.lerp(a, b, fly)!;
    paintSnowflake(
      canvas,
      at,
      lerpDouble(startRadius, 10, fly)!,
      angle: _t * 9,
      twinkle: 0.7,
    );
  }

  static double _easeOut(double t) => 1 - pow(1 - t, 3).toDouble();
}

/// A little burst of star sparkles: when a snowflake is picked up, and
/// around a bonus.
class SparkleBurst extends Component with HasGameReference<SkiGame> {
  SparkleBurst({required this.at, required this.size, this.count = 8})
    : super(priority: 18);

  /// The middle of the burst (world coordinates).
  final Offset at;

  /// How big each sparkle starts.
  final double size;
  final int count;

  static const double life = 0.45;
  double _t = 0;

  @override
  void update(double dt) {
    super.update(dt);
    _t += dt / max(game.timeScale, 0.05);
    if (_t >= life) removeFromParent();
  }

  @override
  void render(Canvas canvas) {
    final p = (_t / life).clamp(0.0, 1.0);
    final out = 1 - pow(1 - p, 3).toDouble();
    for (var i = 0; i < count; i++) {
      final a = i / count * 2 * pi + 0.3;
      final spot = at + Offset(cos(a), sin(a)) * size * (0.6 + 2.6 * out);
      paintSparkle(
        canvas,
        spot,
        size * 0.5 * (1 - p),
        color: i.isEven ? Palette.snowHighlight : Palette.yellow,
        opacity: 1 - p * 0.6,
      );
    }
  }
}
