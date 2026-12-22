import 'dart:math';
import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;

import '../../logic/obstacle_planner.dart';
import '../../logic/run_stats.dart';
import '../../logic/word_flow.dart';
import '../debug_tweaks.dart';
import '../game_settings.dart';
import '../jump_director.dart';
import '../obstacle_sheet.dart';
import '../ski_game.dart';
import '../theme.dart';
import 'popup_text.dart';
import 'snowflake_art.dart';
import '../../logic/themes.dart';

/// The obstacles in the lanes: rocks, snowmen, logs, ice, stumps and SLOW
/// signs.
///
/// [ObstaclePlanner] decides where they go; this places them, draws them
/// (with a soft shadow, sized by the slope's perspective) and handles
/// bumping into one: a stumble and a short slow-down, some of this run's
/// snowflakes bursting out to collect again, a bonk, and the obstacle's
/// own reaction. No life is lost and the spelling streak carries on.
class ObstacleField extends Component with HasGameReference<SkiGame> {
  // Drawn under the skier; the ones already past the skier are drawn
  // over them by [_ObstaclesInFront].
  ObstacleField({Random? random})
    : _random = random ?? Random(),
      planner = ObstaclePlanner(random: random),
      super(priority: 6);

  final Random _random;
  final ObstaclePlanner planner;
  final List<_Obstacle> _obstacles = [];
  late ObstacleSheet _sheet;

  /// The Shop theme's own obstacles, if it has any (see [_art]).
  ObstacleSheet? _themed;

  double? _blockFrom;
  double? _roundBaseZ;
  bool _started = false;

  double _slowLeft = 0;
  double _slowAmount = 0;

  /// How long the slow-down after a hit lasts (seconds).
  static const double slowTime = 1.3;

  /// The skier's own half-width for hits, in lanes (the body, not the
  /// skis and poles).
  static const double skierHalfWidth = 0.18;

  /// Obstacles waiting on the slope (for tests).
  List<ObstacleSpot> get waiting => [for (final o in _obstacles) o.spot];

  /// How many times the skier has bumped into something this run.
  int hits = 0;

  /// Puts an obstacle at [lane] and world z [z], for tests.
  @visibleForTesting
  void addForTest(ObstacleKind kind, {required int lane, required double z}) =>
      _obstacles.add(_Obstacle(ObstacleSpot(lane: lane, z: z, kind: kind)));

  /// Takes away every obstacle still ahead (the victory lap after the
  /// bonus jump is clear).
  void clearAhead() => _obstacles.removeWhere((o) => !o.judged);

  /// Speed after a hit, compared with normal: below 1 for a moment, easing
  /// back up.
  double get speedFactor =>
      _slowLeft <= 0 ? 1 : 1 - _slowAmount * min(1, _slowLeft / 0.6);

  @override
  Future<void> onLoad() async {
    _sheet = ObstacleSheet.loaded ?? await ObstacleSheet.load();
    final theme = ActiveTheme.current.value;
    if (theme.ownObstacles) {
      _themed =
          ObstacleSheet.loadedTheme(theme.id) ??
          await ObstacleSheet.forTheme(theme.id);
    }
    game.world.add(_ObstaclesInFront(this));
  }

  @override
  void update(double dt) {
    super.update(dt);
    if (game.size.x == 0) return;
    _slowLeft = max(0, _slowLeft - dt);

    if (!_started) {
      _started = true;
      planner.restartAt(game.traveled + 2.6); // A calm start.
    }
    _followJumps();

    if (!game.finish.started && !game.stats.ended && !game.jumps.victoryLap) {
      final spots = planner.planUntil(
        game.traveled + game.farDepth + 0.3,
        density: _density,
        blockFrom: _blockFrom,
        laneTaken: _laneTaken,
        minGap: _minGap,
      );
      _obstacles.addAll(spots.map(_Obstacle.new));
    }

    for (final o in List.of(_obstacles)) {
      final d = o.spot.z - game.traveled;
      if (!o.judged && d <= 1) {
        o.judged = true;
        if (_canBeHit && _touches(o)) _hit(o);
      }
      if (o.hit) o.hitTime += dt;
      if (d < game.nearDepth - 0.15) _obstacles.remove(o);
    }
  }

  /// The closest rows may be: roomy at the start, shrinking through the
  /// run to the debug panel's "closest rows by the finish". A hit only
  /// costs snowflakes, so the end can be a real scramble.
  double get _minGap {
    const start = ObstaclePlanner.minRowGap;
    final end = DebugTweaks.obstacleEndGapHundredths.value / 100;
    return start + (end - start) * pow(game.stats.progress, 1.3);
  }

  /// How often rows come now: the debug panel's density, lighter while a
  /// word is being spelled, and building up through the run.
  double get _density {
    final phase = game.wordFlow?.phase;
    final spelling =
        phase == JumpPhase.announcing ||
        phase == JumpPhase.speaking ||
        phase == JumpPhase.showingWord;
    final progress = game.stats.progress;
    // While spelling there are fewer, but a little less so near the end.
    final share = spelling
        ? GameSettings.obstacleWordPhaseShare + 0.3 * progress
        : 1.0;
    // Sparse at first, building up to busy by the finish. The power makes
    // the climb gentle early on and steeper in the last few words.
    const start = GameSettings.obstacleStartShare;
    final end = DebugTweaks.obstacleEndTenths.value / 10;
    final buildUp = start + (end - start) * pow(progress, 1.3);
    return DebugTweaks.obstacleDensity.value * share * buildUp;
  }

  /// Whether a lane near world z [z] is taken: by a snowflake (so a line
  /// of snowflakes never leads into an obstacle), or by the finish arch.
  bool _laneTaken(int lane, double z) {
    if (game.finish.blocksScenery(z)) return true;
    for (final s in game.snowflakes.waiting) {
      if ((s.z - z).abs() < 0.14 && (s.lane - lane).abs() < 0.75) return true;
    }
    return false;
  }

  /// Keeps the runway before the jumps clear, and the snow right after a
  /// landing.
  void _followJumps() {
    final jumps = game.jumps;
    final active =
        jumps.baseZ != null &&
        (jumps.stage == JumpStage.approaching ||
            jumps.stage == JumpStage.onRamp ||
            jumps.stage == JumpStage.airborne);
    if (active && _roundBaseZ != jumps.baseZ) {
      _roundBaseZ = jumps.baseZ;
      _blockFrom = jumps.baseZ! - GameSettings.snowflakeRunway - 0.1;
      _obstacles.removeWhere((o) => o.spot.z >= _blockFrom!);
    } else if (!active && _roundBaseZ != null) {
      _roundBaseZ = null;
      _blockFrom = null;
      planner.restartAt(
        game.traveled + game.farDepth + GameSettings.obstacleClearAfterLanding,
      );
    }
  }

  bool get _canBeHit {
    final skier = game.skier;
    final stage = game.jumps.stage;
    return !skier.isInvincible &&
        !skier.inAir &&
        !skier.isWipingOut &&
        stage != JumpStage.onRamp &&
        stage != JumpStage.airborne &&
        !game.finish.crossed &&
        !game.stats.ended;
  }

  /// Whether the skier, at its current spot, overlaps obstacle [o]'s
  /// hitbox (a bit narrower than the picture, from the debug panel).
  /// The picture to draw for [kind] (bumped or not), and the sheet it's
  /// on: the theme's own if it has one for [kind] (an igloo instead of
  /// the snowman), otherwise the classic one.
  (ObstacleSheet, String) _art(ObstacleKind kind, {bool hit = false}) {
    final themed = _themed;
    if (themed != null && themed.frames.containsKey(kind.frame)) {
      final bumped = '${kind.frame}_hit';
      return (
        themed,
        hit && themed.frames.containsKey(bumped) ? bumped : kind.frame,
      );
    }
    return (_sheet, hit ? (kind.hit ?? kind.frame) : kind.frame);
  }

  /// True when the theme has its own picture for [kind].
  bool _isThemed(ObstacleKind kind) =>
      _themed?.frames.containsKey(kind.frame) ?? false;

  bool _touches(_Obstacle o) {
    final lane = game.laneWidth;
    final x = game.screenX(game.laneWorldX(o.spot.lane), 1);
    final hitbox = DebugTweaks.obstacleHitbox.value / 100;
    final (sheet, frame) = _art(o.spot.kind);
    final half = sheet.widthInLanes(frame) / 2 * hitbox;
    return (x - game.skier.x).abs() < (half + skierHalfWidth) * lane;
  }

  void _hit(_Obstacle o) {
    hits++;
    // A little slower for the rest of the run, too.
    game.stats.nudgePace(-DebugTweaks.hitSpeedLossHundredths.value / 100);
    o.hit = true;
    final kind = o.spot.kind;
    final skier = game.skier;
    final ground = _groundSpot(o.spot, 1);
    game.wordFlow?.sounds.bonk();
    game.world.add(SnowPuff(at: ground, size: game.laneWidth * 0.5));

    // How the skier reacts.
    final slowdown = DebugTweaks.obstacleSlowdown.value / 100;
    switch (kind) {
      case ObstacleKind.log:
        skier.stumble(big: true); // A bigger bounce.
        _slow(min(0.9, slowdown * 1.4));
      case ObstacleKind.ice:
        skier.spinOut();
        _slow(slowdown);
      default:
        skier.stumble();
        _slow(slowdown);
    }
    skier.makeInvincible(DebugTweaks.invincibleTenths.value / 10);

    // How the obstacle reacts.
    switch (kind) {
      case ObstacleKind.snowman when !_isThemed(kind):
        // The head pops off and rolls away. (A theme's own obstacle, like
        // the igloo, has its own bumped picture instead.)
        final headY =
            ground.dy -
            _sheet.frame('snowman').source.height /
                _sheet.pixelsPerLane *
                game.laneWidth *
                0.72;
        game.world.add(
          RollingHead(
            sheet: _sheet,
            worldX: game.laneWorldX(o.spot.lane),
            z: o.spot.z,
            startHeight: ground.dy - headY,
            direction: skier.x < ground.dx ? 1 : -1,
          ),
        );
      case ObstacleKind.rock:
        // Its snow comes off in a big puff.
        game.world.add(
          SnowPuff(
            at: ground.translate(0, -game.laneWidth * 0.25),
            size: game.laneWidth * 0.8,
            count: 11,
          ),
        );
      default:
        break;
    }

    game.stats.recordHit();
    _loseSnowflakes();
  }

  void _slow(double amount) {
    _slowAmount = amount.clamp(0.0, 0.9);
    _slowLeft = slowTime;
  }

  /// Some of this run's snowflakes burst out to bounce across the lanes,
  /// and a red "-X" floats up from the counter.
  void _loseSnowflakes() {
    final stats = game.stats;
    final lost = RunStats.snowflakeLoss(
      stats.snowflakesEarned,
      percent: DebugTweaks.snowflakeLossPercent.value,
    );
    if (lost <= 0) return;
    stats.loseSnowflakes(lost);

    final skier = game.skier;
    final startX = skier.x - game.size.x / 2; // World x at the skier.
    for (var i = 0; i < lost; i++) {
      game.world.add(
        LooseSnowflake(
          worldX: startX,
          z: game.traveled + 1,
          sideways:
              (i.isEven ? 1 : -1) *
              (0.6 + _random.nextDouble() * 1.4) *
              game.laneWidth,
          drift: -0.12 + _random.nextDouble() * 0.35,
          bounceHeight: game.laneWidth * (0.45 + _random.nextDouble() * 0.4),
          phase: _random.nextDouble(),
        ),
      );
    }
    final counter = game.snowflakeTarget ?? Offset(game.size.x - 40, 40);
    game.world.add(
      PopupText(
        '-$lost',
        at: counter + Offset(0, 40 + game.viewTop),
        color: Palette.red,
      ),
    );
  }

  /// Where obstacle [spot] touches the snow at depth [d] (world coords).
  Offset _groundSpot(ObstacleSpot spot, double d) {
    final p = game.project(game.laneWorldX(spot.lane), d);
    return Offset(p.x, p.y);
  }

  @override
  void render(Canvas canvas) => _draw(canvas, front: false);

  /// Draws the obstacles behind the skier, or (with [front]) the ones the
  /// skier has passed, which are nearer and so drawn over them.
  void _draw(Canvas canvas, {required bool front}) {
    final far = game.farDepth + 0.1;
    final shown = [
      for (final o in _obstacles)
        if (o.spot.z - game.traveled < far &&
            (o.spot.z - game.traveled < 1) == front)
          o,
    ]..sort((a, b) => b.spot.z.compareTo(a.spot.z)); // Far ones first.

    for (final o in shown) {
      final d = o.spot.z - game.traveled;
      if (d <= 0.1) continue;
      final lanePx = game.laneWidth / d;
      final ground = _groundSpot(o.spot, d);
      final kind = o.spot.kind;
      final (sheet, frame) = _art(kind, hit: o.hit);

      // A soft shadow (the ice lies flat, so it has none).
      if (kind != ObstacleKind.ice) {
        final w = sheet.widthInLanes(_art(kind).$2) * 0.7 * lanePx;
        canvas.drawOval(
          Rect.fromCenter(center: ground, width: w, height: w * 0.24),
          Paint()..color = Scene.snowShadow.withValues(alpha: 0.75),
        );
      }

      // A hit obstacle wobbles for a moment; the SLOW sign tips over.
      var angle = 0.0;
      if (o.hit && o.hitTime < 0.4) {
        angle = sin(o.hitTime * 40) * 0.08 * (1 - o.hitTime / 0.4);
      }
      sheet.render(canvas, frame, at: ground, lanePixels: lanePx, angle: angle);
    }
  }
}

class _Obstacle {
  _Obstacle(this.spot);

  final ObstacleSpot spot;

  /// True once it has reached the skier (hit or missed).
  bool judged = false;

  /// True once the skier has bumped into it.
  bool hit = false;
  double hitTime = 0;
}

/// Draws the obstacles the skier has already passed, over the skier.
class _ObstaclesInFront extends Component {
  _ObstaclesInFront(this.field) : super(priority: 11);

  final ObstacleField field;

  @override
  void render(Canvas canvas) => field._draw(canvas, front: true);
}

/// The snowman's head, popping off and rolling away across the slope.
class RollingHead extends Component with HasGameReference<SkiGame> {
  RollingHead({
    required this.sheet,
    required this.worldX,
    required this.z,
    required this.startHeight,
    required this.direction,
  }) : super(priority: 12);

  final ObstacleSheet sheet;
  double worldX, z;

  /// How high above the snow it starts (screen pixels, at the skier).
  final double startHeight;

  /// 1 = rolls right, -1 = rolls left.
  final int direction;

  static const double life = 1.4;
  double _t = 0;

  @override
  void update(double dt) {
    super.update(dt);
    _t += dt;
    // Rolls sideways, and nearly keeps up with the skier so it's seen.
    worldX += direction * game.laneWidth * 1.8 * dt;
    z += game.depthSpeed * 0.85 * dt;
    if (_t >= life) removeFromParent();
  }

  @override
  void render(Canvas canvas) {
    final d = z - game.traveled;
    if (d <= 0.2) return;
    final p = game.project(worldX, d);
    final lanePx = game.laneWidth / d;
    final radius =
        sheet.frame('snowman_head').source.height /
        sheet.pixelsPerLane *
        lanePx /
        2;
    // Pops up, then drops to the snow and rolls.
    final pop = _t < 0.45
        ? startHeight / d * (1 - _t / 0.45) + sin(_t / 0.45 * pi) * radius * 1.5
        : 0.0;
    final at = Offset(p.x, p.y - radius - pop);
    final fade = (1 - (_t - life + 0.4) / 0.4).clamp(0.0, 1.0);
    final roll = direction * _t * 9;
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(p.x, p.y),
        width: radius * 1.6,
        height: radius * 0.4,
      ),
      Paint()..color = Scene.snowShadow.withValues(alpha: 0.7 * fade),
    );
    sheet.render(
      canvas,
      'snowman_head',
      at: at,
      lanePixels: lanePx,
      angle: roll,
      paint: Paint()
        ..color = Color.fromRGBO(0, 0, 0, fade)
        ..filterQuality = FilterQuality.medium,
    );
  }
}

/// One of the snowflakes knocked loose in a hit: it bounces across the
/// lanes for about two seconds and can be picked up again before it
/// fades.
class LooseSnowflake extends Component with HasGameReference<SkiGame> {
  LooseSnowflake({
    required this.worldX,
    required this.z,
    required this.sideways,
    required this.drift,
    required this.bounceHeight,
    required this.phase,
  }) : super(priority: 12);

  double worldX, z;

  /// Sideways speed (world pixels per second).
  double sideways;

  /// Moves down the slope a little faster (+) or slower (−) than the
  /// skier, so the snowflakes spread out ahead and behind.
  final double drift;

  /// How high the first bounce goes (screen pixels at the skier).
  final double bounceHeight;
  final double phase;

  static const double life = 2.0;

  /// Too soon after bursting out to pick up again (seconds).
  static const double catchDelay = 0.35;
  double _t = 0;

  /// True if it can be picked up now.
  bool get catchable => _t >= catchDelay && _t < life;

  double get _height =>
      (sin((_t * 2.4 + phase) * pi)).abs() * bounceHeight * exp(-_t * 0.9);

  double get _fade => (1 - (_t - life + 0.6) / 0.6).clamp(0.0, 1.0);

  @override
  void update(double dt) {
    super.update(dt);
    _t += dt;
    z += game.depthSpeed * (1 + drift) * dt;
    worldX += sideways * dt;
    // Bounce off the edges of the run.
    final edge = game.pisteHalfWidth - game.laneWidth * 0.2;
    if (worldX.abs() > edge) {
      worldX = worldX.sign * edge;
      sideways = -sideways;
    }
    sideways *= exp(-dt * 0.6); // Slowing down.

    // Picked up again?
    if (catchable && !game.skier.inAir) {
      final d = z - game.traveled;
      final reach =
          DebugTweaks.snowflakePickupRadius.value / 100 * game.laneWidth;
      final x = game.screenX(worldX, 1);
      if ((d - 1).abs() < 0.06 &&
          (x - game.skier.x).abs() < reach &&
          _height < game.laneWidth * 0.6) {
        game.snowflakes.collectAt(_spot(d));
        removeFromParent();
        return;
      }
    }
    if (_t >= life) removeFromParent();
  }

  Offset _spot(double d) {
    final p = game.project(worldX, d);
    final r = game.laneWidth * 0.15 / d;
    return Offset(p.x, p.y - r - _height / d);
  }

  @override
  void render(Canvas canvas) {
    final d = z - game.traveled;
    if (d <= 0.2) return;
    final p = game.project(worldX, d);
    final r = game.laneWidth * 0.15 / d;
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(p.x, p.y),
        width: r * 1.4,
        height: r * 0.4,
      ),
      Paint()..color = Scene.snowShadow.withValues(alpha: 0.6 * _fade),
    );
    paintSnowflake(
      canvas,
      _spot(d),
      r,
      angle: _t * 4 + phase * 6,
      twinkle: 0.4,
      opacity: _fade,
    );
  }
}

/// A puff of snow: white blobs bursting out and fading.
class SnowPuff extends Component with HasGameReference<SkiGame> {
  SnowPuff({required this.at, required this.size, this.count = 8})
    : super(priority: 12);

  /// The middle of the puff (world coordinates).
  final Offset at;
  final double size;
  final int count;

  static const double life = 0.5;
  double _t = 0;

  @override
  void update(double dt) {
    super.update(dt);
    _t += dt;
    if (_t >= life) removeFromParent();
  }

  @override
  void render(Canvas canvas) {
    final p = (_t / life).clamp(0.0, 1.0);
    final out = 1 - pow(1 - p, 2).toDouble();
    for (var i = 0; i < count; i++) {
      final a = -pi * (0.1 + 0.8 * i / max(1, count - 1)); // Upward fan.
      final spot = at + Offset(cos(a), sin(a) * 0.8) * size * out;
      final r = size * (0.22 + 0.08 * (i % 3)) * (1 - p * 0.5);
      canvas.drawCircle(
        spot,
        r,
        Paint()..color = Scene.snowShadow.withValues(alpha: 0.6 * (1 - p)),
      );
      canvas.drawCircle(
        spot.translate(0, -r * 0.15),
        r * 0.85,
        Paint()..color = Scene.snowHighlight.withValues(alpha: 1 - p),
      );
    }
  }
}
