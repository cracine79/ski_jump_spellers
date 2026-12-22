import 'dart:math';
import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flame/events.dart';
import 'package:flame/game.dart';
import 'package:flutter/foundation.dart' show ValueNotifier;

import 'components/obstacles.dart';
import 'components/scenery.dart';
import 'components/ski_tracks.dart';
import 'components/skier.dart';
import 'components/snow_background.dart';
import 'components/snow_spray.dart';
import 'components/snowflakes.dart';
import 'components/snowfall.dart';
import 'components/word_sign.dart';
import 'course_finish.dart';
import 'jump_director.dart';
import 'skier_moves.dart';
import '../logic/jump_round.dart';
import '../logic/reaction.dart';
import '../logic/run_stats.dart';
import '../logic/word_flow.dart';
import 'debug_tweaks.dart';
import 'game_settings.dart';
import '../logic/themes.dart';

/// The main Flame game: a skier heading downhill in one of three lanes.
///
/// ## How the 3D look works
///
/// Everything on the slope has a **world x** (sideways, in pixels as seen at
/// the skier) and a **depth** `d` (how far ahead it is). The skier is always
/// at depth 1. Something at depth 2 is twice as far away, so it's drawn at
/// half the size and closer to the horizon.
///
/// As we ski, [traveled] grows, and every object's depth (its world z minus
/// [traveled]) shrinks, so it slides down the screen, speeding up and
/// growing as it approaches, just like real perspective.
class SkiGame extends FlameGame with DragCallbacks {
  /// [wordFlow] runs the spelling announcements. It's optional so the
  /// game can run without speech (for example in tests).
  ///
  /// [stats] keeps the lives, score and streak; the screen passes its own
  /// so it can show them. One is made if it's left out.
  SkiGame({
    this.wordFlow,
    RunStats? stats,
    Reaction? reaction,
    this.jumpLeadSeconds = GameSettings.jumpLeadSeconds,
    Random? random,
  }) : stats = stats ?? RunStats(),
       reaction = reaction ?? Reaction(),
       _random = random ?? Random();

  static const int laneCount = 3;

  final WordFlow? wordFlow;

  /// Lives, score, streak and pace for this run.
  final RunStats stats;

  /// The skier's face in the corner (the screen shows it).
  final Reaction reaction;

  /// Seconds from the gapped word appearing to the jumps arriving.
  final double jumpLeadSeconds;

  final Random _random;

  late final Skier skier;
  late final SceneryLayer sceneryLayer;
  late final SnowSpray spray;
  late final JumpDirector jumps;
  late final CourseFinish finish;
  late final SnowflakeField snowflakes;
  late final ObstacleField obstacles;

  /// On the bonus jump, the tricks to pick from while the skier hangs in
  /// the air (the screen shows them as buttons); null the rest of the
  /// time.
  final ValueNotifier<List<Trick>?> trickChoices = ValueNotifier(null);

  /// The player tapped one of [trickChoices].
  void pickTrick(Trick trick) => jumps.pickTrick(trick);

  /// The gapped word above the skier (null when there's no word flow).
  WordSign? wordSign;

  /// How far we've skied, in depth units.
  double traveled = 0;

  /// Seconds since the game started (for twinkles and waving flags).
  double time = 0;

  // Swipe tracking.
  double _dragDistance = 0;
  bool _swipeHandled = false;

  // ── Perspective ────────────────────────────────────────────────

  /// The vanishing point, above the top of the screen. Moving it higher
  /// makes the perspective gentler.
  double get horizonY => -size.y * 1.0;

  /// Where the skier sits on screen (depth 1).
  double get skierY => size.y * 0.76;

  /// The bottom edge of the counters along the top of the screen (back
  /// button, score, progress bar), in screen pixels. The game screen
  /// measures it and sets it, so the floating letters wait below it.
  double hudBottom = 0;

  /// Where the snowflake counter is on screen (the middle of its icon), so
  /// collected snowflakes can fly into it. Set by the game screen.
  Offset? snowflakeTarget;

  double get _depthSpan => skierY - horizonY;

  /// The current speed compared with normal: below 1 while easing off
  /// for the jumps, above 1 when speeding into takeoff.
  double speedFactor = 1;

  /// How fast the snow passes the skier, in screen pixels per second.
  double get scrollSpeed => _normalScrollSpeed * speedFactor;

  /// Speed at normal pace, which rises with right answers and drops after
  /// wipeouts (see [RunStats.pace]).
  /// Also faster the nearer the finish ([courseBoost]), never above the
  /// [speedLimit].
  double get _normalScrollSpeed => size.y * 0.6 * normalSpeed;

  /// Normal speed compared with the start of a run (pace and how near
  /// the finish, before easing off for jumps or bumps).
  double get normalSpeed => min(speedLimit, stats.pace * courseBoost);

  /// The speed limit: low at the start of the course, rising to the top
  /// speed at the finish (both from the debug panel). Like [courseBoost],
  /// it eases towards its new value after each word.
  late double speedLimit = _speedLimitTarget;

  double get _speedLimitTarget {
    final start = DebugTweaks.speedLimitStartTenths.value / 10;
    final top = DebugTweaks.topSpeedTenths.value / 10;
    return start + (max(start, top) - start) * stats.progress;
  }

  /// How fast we're going right now, compared with normal: what the
  /// speedometer shows (in mph, times [GameSettings.mphAtNormal]).
  double get currentSpeed => normalSpeed * speedFactor;

  /// The speedometer reading, in mph. Updated as the speed changes.
  final ValueNotifier<double> speedMph = ValueNotifier(0);

  /// Extra speed from how far along the course we are: 1 at the start,
  /// up to 1 + [DebugTweaks.endSpeedUp]% at the finish. It eases towards
  /// its new value after each word instead of jumping.
  double courseBoost = 1;

  double get _courseBoostTarget =>
      1 + DebugTweaks.endSpeedUp.value / 100 * pow(stats.progress, 1.5);

  /// The same speed in depth units per second.
  double get depthSpeed => scrollSpeed / _depthSpan;

  /// Screen y for something at depth [d].
  double yAtDepth(double d) => horizonY + _depthSpan / d;

  /// Depth of whatever is drawn at screen y.
  double depthAtY(double y) => _depthSpan / (y - horizonY);

  /// Screen x for something at [worldX] and depth [d].
  double screenX(double worldX, double d) => size.x / 2 + worldX / d;

  /// Screen position for a point on the slope.
  Vector2 project(double worldX, double d) =>
      Vector2(screenX(worldX, d), yAtDepth(d));

  /// Converts pixels along the slope (as seen at the skier) to depth units.
  double pixelsToDepth(double px) => px / _depthSpan;

  // ── Camera pan ─────────────────────────────────────────────────
  //
  // During a jump the camera pans down the slope, which slides the world
  // up the screen by [cameraPan] pixels. These give the part of the world
  // currently on screen.

  double get cameraPan => jumps.cameraPan;

  /// How fast game time runs compared with real time (below 1 during the
  /// slow motion at the top of a jump).
  double get timeScale => isLoaded ? jumps.timeScale : 1;
  double get viewTop => cameraPan;
  double get viewBottom => size.y + cameraPan;

  /// Depth at the top and bottom edges of the screen.
  double get farDepth => depthAtY(viewTop);
  double get nearDepth => depthAtY(viewBottom);

  // ── The run and its lanes ──────────────────────────────────────

  /// Half the width of the groomed run, in world pixels. Capped so the
  /// lanes don't get huge on an iPad.
  double get pisteHalfWidth => pisteHalfWidthFor(size.x);

  /// The run's half-width for a screen [width]: 62% of the screen,
  /// at most 460 pixels wide in total.
  static double pisteHalfWidthFor(double width) => min(width * 0.62, 460.0) / 2;

  double get laneWidth => pisteHalfWidth * 2 / laneCount;

  /// World x of the middle of [lane] (0 = left, 1 = middle, 2 = right).
  double laneWorldX(int lane) => (lane - (laneCount - 1) / 2) * laneWidth;

  /// Screen x of the middle of [lane] at the skier's depth.
  double laneCenterX(int lane) => screenX(laneWorldX(lane), 1);

  // ── Setup ──────────────────────────────────────────────────────

  @override
  Color backgroundColor() => Scene.snowShade;

  @override
  Future<void> onLoad() async {
    // Make (0, 0) the top-left corner of the screen, like normal Flutter.
    camera.viewfinder.anchor = Anchor.topLeft;

    skier = Skier();
    sceneryLayer = SceneryLayer();
    spray = SnowSpray();
    jumps = JumpDirector(random: _random);
    finish = CourseFinish(random: _random);
    snowflakes = SnowflakeField(random: _random);
    obstacles = ObstacleField(random: _random);
    await world.addAll([
      SnowBackground(),
      SkiTracks(),
      Snowfall.back(),
      spray,
      sceneryLayer,
      snowflakes,
      obstacles,
      skier,
      Snowfall.front(),
      jumps,
      finish,
    ]);
    if (wordFlow != null) {
      await world.add(wordSign = WordSign(wordFlow!));
    }
  }

  @override
  void update(double dt) {
    // During slow motion, game time runs slower than real time.
    final gameDt = dt * timeScale;

    // Move first, so every component sees the same values this frame.
    // Slower for a moment after bumping into an obstacle.
    final target = _targetSpeed() * (isLoaded ? obstacles.speedFactor : 1);
    speedFactor += (target - speedFactor) * (1 - exp(-gameDt * 4));
    courseBoost +=
        (_courseBoostTarget - courseBoost) * (1 - exp(-gameDt * 0.8));
    speedLimit += (_speedLimitTarget - speedLimit) * (1 - exp(-gameDt * 0.8));
    final mph = currentSpeed * GameSettings.mphAtNormal;
    if ((mph - speedMph.value).abs() >= 0.25) speedMph.value = mph;
    if (isLoaded && !stats.ended && !finish.crossed) stats.recordSpeed(mph);
    traveled += depthSpeed * gameDt;
    time += gameDt;
    super.update(gameDt);
    if (!isLoaded) return;
    camera.viewfinder.position = Vector2(0, cameraPan);
    _scheduleJumps();
    _updateReaction(gameDt);
  }

  /// Nervous while jumps are in sight or underfoot; otherwise neutral.
  void _updateReaction(double dt) {
    final d = roundDepth;
    final jumpsInSight =
        d != null &&
        d < farDepth + 0.1 &&
        (jumps.stage == JumpStage.approaching ||
            jumps.stage == JumpStage.onRamp);
    reaction.background = jumpsInSight ? Mood.nervous : Mood.neutral;
    reaction.update(dt);
  }

  // ── Jumps ──────────────────────────────────────────────────────

  /// Depth of the current jumps (1 = at the skier), or null.
  double? get roundDepth => isLoaded ? jumps.roundDepth : null;

  int _spawnedForJump = 0;

  void _scheduleJumps() {
    final flow = wordFlow;
    // No more words once the run is over or the finish line is coming.
    if (flow == null || stats.ended || finish.started) return;

    // The first jump, shortly after the run starts. (After that, the jump
    // director starts each word once the last one has cleared.)
    if (flow.phase == JumpPhase.idle && flow.jumpCount == 0 && time > 1.5) {
      flow.startJump();
      return;
    }

    // The gapped word has appeared: send the jumps for it.
    if (flow.phase == JumpPhase.showingWord &&
        flow.jumpCount != _spawnedForJump &&
        jumps.stage == JumpStage.none) {
      _spawnedForJump = flow.jumpCount;
      jumps.startRound(
        JumpRound.create(flow.word!, random: _random),
        traveled + depthForLead(leadFor(flow)),
      );
    }
  }

  /// Seconds until the jumps arrive, from the word appearing: at least
  /// [jumpLeadSeconds], and long enough to leave
  /// [GameSettings.quietBeforeJump] after the sentence ends.
  double leadFor(WordFlow flow) => max(
    jumpLeadSeconds,
    flow.voiceAfterShown.inMilliseconds / 1000 + GameSettings.quietBeforeJump,
  );

  // ── Speed around the jumps ─────────────────────────────────────
  //
  // While the jumps are out of sight we ski at normal speed. As they come
  // into view we ease off (so there's time to read the signs), then speed
  // up into takeoff. After the jumps, speed eases back to normal.

  /// The speed we should be heading towards.
  double _targetSpeed() {
    if (!isLoaded) return 1;
    if (jumps.speedHold != null) return jumps.speedHold!; // In the air.
    if (stats.ended) return 0.3; // Run over: a slow, gentle glide.
    if (finish.crossed) return CourseFinish.glideSpeed; // Celebrating.
    if (skier.isWipingOut) return 0.15; // In a hazard: picking ourselves up.
    final after = jumps.speedAfterLanding; // A boost, or taking it easy.
    if (after != null) return after;
    return speedForJumpDepth(roundDepth);
  }

  /// Speed (compared with normal) when the jumps are at depth [d]:
  /// normal while they're out of sight (the floating letters are already
  /// showing), then speeding up all the way in to takeoff. Never slower
  /// near the jumps: that felt like braking.
  double speedForJumpDepth(double? d) {
    if (d == null || d < 0.85) return 1;
    final far = farDepth;
    if (d > far) return 1; // Out of sight.
    return _mix(
      1,
      GameSettings.takeoffSpeed,
      _smooth((far - d) / (far - 1)), // Faster and faster into takeoff.
    );
  }

  /// How far away (in depth) to place the jumps so they reach the skier
  /// [seconds] from now, allowing for the slow-down on the way in.
  /// Never closer than just over the top of the screen, so they always
  /// come into view from the distance.
  double depthForLead(double seconds) {
    final base = _normalScrollSpeed / _depthSpan; // Depth per second at 1×.
    const step = 0.005;
    var d = 1.0, t = 0.0;
    while (t < seconds && d < 100) {
      t += step / (base * speedForJumpDepth(d + step / 2));
      d += step;
    }
    return max(d, farDepth + 0.2);
  }

  static double _smooth(double t) {
    final x = t.clamp(0.0, 1.0);
    return x * x * (3 - 2 * x);
  }

  static double _mix(double a, double b, double t) => a + (b - a) * t;

  // ── Swipes ─────────────────────────────────────────────────────
  //
  // A swipe counts as soon as the finger has moved far enough sideways,
  // so the skier reacts while the finger is still moving. A quick flick
  // that ends before reaching that distance also counts.

  static const double _swipeDistance = 30;
  static const double _flickSpeed = 400;

  @override
  void onDragStart(DragStartEvent event) {
    super.onDragStart(event);
    _dragDistance = 0;
    _swipeHandled = false;
  }

  @override
  void onDragUpdate(DragUpdateEvent event) {
    super.onDragUpdate(event);
    if (_swipeHandled) return;
    _dragDistance += event.localDelta.x;
    if (_dragDistance.abs() >= _swipeDistance) {
      _swipe(_dragDistance);
    }
  }

  @override
  void onDragEnd(DragEndEvent event) {
    super.onDragEnd(event);
    if (!_swipeHandled && event.velocity.x.abs() >= _flickSpeed) {
      _swipe(event.velocity.x);
    }
  }

  void _swipe(double direction) {
    _swipeHandled = true;
    // No steering on the ramp, in the air, over the finish line, or once
    // the run is over.
    if (!jumps.canSteer || finish.crossed || stats.ended) return;
    final to = (skier.lane + (direction < 0 ? -1 : 1)).clamp(0, laneCount - 1);
    if (jumps.laneClosed(to)) return; // No jump there: fenced off.
    if (to != skier.lane) wordFlow?.sounds.swoosh();
    skier.lane = to;
  }
}
