import 'dart:math';
import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flame/sprite.dart';

import '../landing_sheet.dart';
import '../ski_game.dart';
import '../skier_moves.dart';
import '../skier_sheet.dart';
import '../theme.dart';
import '../../logic/themes.dart';

/// What the skier is doing, which decides the animation.
enum SkierPose {
  /// Gliding along (the glide_cycle loop).
  glide,

  /// Sliding over to another lane (turn_left or turn_right).
  turn,

  /// Riding up a ramp, crouching to spring.
  crouch,

  /// In the air: springing up, then a trick (or a flail if wrong).
  air,

  /// Touching down after a clean jump.
  landing,

  /// Celebrating a clean landing.
  fistPump,

  /// A wobble after hitting something.
  stumble,

  /// A crash after a wrong answer.
  wipeout,

  /// Over the finish line: skid to a stop and hold the last frame.
  finish,
}

/// The player's skier, drawn from the sprite sheet
/// (the chosen character's skier_sheet.png).
///
/// The skier keeps the same box as always: 60 × 108 "grid units", with
/// the anchor at the feet. Everything else in the game (the spray, the ski
/// tracks, the word sign) works from that box, so only the drawing inside
/// it changed. The picture is sized so the helmet is [_helmetSize] grid
/// units wide (so swapping in new art with different proportions keeps the
/// character the same size), with the bottom of the skis at [_skiBottom].
///
/// Which animation plays is decided by [pose]: the jump director and the
/// finish line call [crouch], [takeOff], [startTrick], [land], [wipeOut]
/// and [celebrate]; lane changes show a turn on their own. The animations
/// themselves (frames and timings) are listed in skier_moves.dart.
class Skier extends PositionComponent with HasGameReference<SkiGame> {
  Skier() : super(anchor: const Anchor(0.5, _feetY / _gridH), priority: 10);

  // ── The box ────────────────────────────────────────────────────

  static const double _gridW = 60, _gridH = 108, _feetY = 80;

  /// Where the bottom of the skis is drawn, in grid units.
  static const double _skiBottom = 104;

  /// How wide the helmet is drawn, in grid units.
  static const double _helmetSize = 24.2;

  /// Which lane the skier is heading for: 0 = left, 1 = middle, 2 = right.
  int lane = 1;

  bool _placed = false;

  /// False until the first update has put the skier in its lane.
  bool get isPlaced => _placed;

  void moveLeft() => lane = max(0, lane - 1);
  void moveRight() => lane = min(SkiGame.laneCount - 1, lane + 1);

  /// Screen pixels per grid unit.
  double get gridScale => size.x / _gridW;

  /// The top of the skier in the air (screen y): above the tallest trick
  /// pose (the backflip stretches out a long way), allowing for the air
  /// height and for looking bigger when high up. The word bubble floats
  /// above this during a jump so it never covers a trick.
  double get airborneTop {
    final s = gridScale;
    final lift = airHeight / s + _hop; // Grid units, as in render.
    final pixels = _helmetSize / _sheet.helmetWidth;
    final middle = _skiBottom - _glideHeight * pixels * 0.58;
    final top = middle - _airReach * pixels;
    final grow = 1 + lift / 300;
    final local = _skiBottom + (top - _skiBottom) * grow - lift;
    return y - size.y * anchor.y + local * s;
  }

  /// How far the tallest airborne pose reaches above its middle, in sheet
  /// pixels.
  late final double _airReach = _sheet.frames.values
      .where((f) => f.isAirborne)
      .fold(0.0, (most, f) => max(most, f.anchor.dy - f.offset.dy));

  /// Half the distance between the skis, in screen pixels.
  double get skiGap => 6 * gridScale;

  /// The screen point midway between the two ski tails.
  Vector2 get skiTail {
    final tailLength = (_skiBottom - 4 - _feetY) * gridScale;
    return Vector2(
      x + _sway * gridScale - sin(angle) * tailLength,
      y + cos(angle) * tailLength,
    );
  }

  // ── State ──────────────────────────────────────────────────────

  SkierPose _pose = SkierPose.glide;
  SkierPose get pose => _pose;

  /// How high off the snow the skier is (riding up a ramp or in the air),
  /// in screen pixels. Set by the jump director.
  double airHeight = 0;

  /// True while off the snow.
  bool get inAir => airHeight > 0.5;

  /// True while crashing and picking ourselves up.
  bool get isWipingOut => _pose == SkierPose.wipeout;

  /// True while wobbling after hitting something.
  bool get isStumbling => _pose == SkierPose.stumble;

  /// True once over the finish line.
  bool get isCelebrating => _pose == SkierPose.finish;

  /// The trick being done in the air (null if none).
  Trick? get trick => _trick;
  Trick? _trick;

  /// True while a trick plays: it runs on real seconds, not slow-motion
  /// game seconds, so the spin turns at an even pace on screen.
  bool _realTime = false;

  /// How hard we're turning: -1 = hard left, 0 = straight, 1 = hard right.
  double turn = 0;

  /// The frame being shown, e.g. "glide_cycle_2".
  String get currentFrame => _still ?? _clip.frame;

  late SkierSheet _sheet;
  late _Clip _clip;
  final List<(SkierPose, SkierMove)> _queue = [];
  String? _still; // A frame chosen directly instead of by the animation.

  double _t = 0;
  double _sway = 0; // Side-to-side, in grid units.
  final Paint _paint = Paint()..filterQuality = FilterQuality.medium;

  @override
  Future<void> onLoad() async {
    // Use the sheet straight away if it's already loaded (it usually is:
    // the game screen starts loading it early).
    _sheet = SkierSheet.loaded ?? await SkierSheet.load();
    _clip = _Clip(SkierMoves.glide, _sheet);
  }

  // ── What the game tells us ─────────────────────────────────────

  /// Riding up the ramp: crouch, deeper, then spring up as we reach the
  /// lip. [progress] is how far up the ramp, 0 to 1.
  void crouch(double progress) {
    if (_pose != SkierPose.crouch) _setPose(SkierPose.crouch);
    _queue.clear();
    final frames = SkierMoves.crouch;
    final i = progress < 0.45 ? 0 : (progress < 0.85 ? 1 : 2);
    _still = frames[i];
  }

  /// Leaving the lip: spring up and wait for the letters to land.
  void takeOff() {
    _setPose(SkierPose.air);
    _queue.clear();
    _trick = null;
    _still = SkierMoves.crouch.last;
  }

  /// The letters were right: do [trick], fitted into [seconds] (the rest
  /// of the time in the air). Holds its last frame until landing.
  void startTrick(Trick trick, double seconds) {
    _play(SkierPose.air, trick.fitTo(seconds));
    _trick = trick;
    _realTime = true;
  }

  /// The letters were wrong: flail in the air.
  void flail() => _play(SkierPose.air, SkierMoves.flail);

  /// Touchdown after a clean jump: land, fist pump (twice after a super
  /// trick), then glide.
  void land({bool big = false}) {
    _play(
      SkierPose.landing,
      SkierMoves.landing,
      then: [
        (SkierPose.fistPump, SkierMoves.fistPump),
        if (big) (SkierPose.fistPump, SkierMoves.fistPump),
      ],
    );
  }

  /// A crash after a wrong answer, then back up and gliding.
  void wipeOut() => _play(SkierPose.wipeout, SkierMoves.wipeout);

  /// Landed in a hazard after a wrong answer: a reaction to match it, then
  /// back up and gliding. All of it counts as wiping out (no steering).
  void hazardLanding(LandingKind kind) {
    const w = SkierPose.wipeout;
    switch (kind) {
      case LandingKind.moguls:
        // Bounce over the bumps, then wipe out.
        _play(w, SkierMoves.mogulBumps, then: [(w, SkierMoves.wipeout)]);
        _bounce(4, 0.22, 10);
      case LandingKind.powder:
        // Faceplant, buried to the waist, then pop out.
        _play(w, SkierMoves.faceplant, then: [(w, SkierMoves.popOut)]);
        _buriedLeft = buriedTime;
      case LandingKind.hay:
        // Boing! A big bounce off the bales, then down in a heap.
        _play(w, SkierMoves.boing, then: [(w, SkierMoves.sitDazed)]);
        _bounce(1, 0.62, 34);
      case LandingKind.fence:
        // Tangled in the fence, wriggling free.
        _play(w, SkierMoves.tangled, then: [(w, SkierMoves.popOut)]);
        _tangledLeft = tangledTime;
      case LandingKind.pond:
        // A long spin-out, sliding across the ice and back.
        _play(w, SkierMoves.iceSpin, then: [(w, SkierMoves.dazed)]);
        _slideLeft = slideTime;
      case LandingKind.bushes:
        // Tumble through (the leaves fly: see the jump director).
        _play(w, SkierMoves.wipeout);
      case LandingKind.chevrons || LandingKind.flags:
        land();
    }
  }

  /// Deep powder: how long the skier is buried (seconds), from landing.
  static const double buriedTime = 1.26;
  double _buriedLeft = 0;

  /// Safety fence: how long the skier wriggles in it.
  static const double tangledTime = 1.2;
  double _tangledLeft = 0;

  /// Frozen pond: how long the slide across the ice lasts.
  static const double slideTime = 1.2;
  double _slideLeft = 0;

  /// True while buried in powder (for tests).
  bool get isBuried => _buriedLeft > 0;

  /// True while tangled in the fence (for tests).
  bool get isTangled => _tangledLeft > 0;

  /// Hit something: a wobble, then gliding. A [big] one (a log) is slower,
  /// with a bounce into the air.
  void stumble({bool big = false}) {
    _play(SkierPose.stumble, big ? SkierMoves.bigStumble : SkierMoves.stumble);
    if (big) _bounce(1, hopTime, hopHeight);
  }

  /// Slid on ice: a quick spin round, then gliding.
  void spinOut() => _play(SkierPose.stumble, SkierMoves.spinOut);

  /// Can't be hit again for [seconds]; the skier blinks meanwhile.
  void makeInvincible(double seconds) => _invincibleLeft = seconds;

  /// True while blinking after a hit: obstacles can't hit us.
  bool get isInvincible => _invincibleLeft > 0;
  double _invincibleLeft = 0;

  /// The bounce after hitting a log: how long, and how high (grid units).
  static const double hopTime = 0.45, hopHeight = 16;

  // Bounces: [_hops] hops, each [_hopEach] seconds and [_hopHigh] high.
  int _hops = 0;
  double _hopEach = 1, _hopHigh = 0, _hopT = 0;

  void _bounce(int hops, double each, double height) {
    _hops = hops;
    _hopEach = each;
    _hopHigh = height;
    _hopT = 0;
  }

  /// How high the bounce is right now, in grid units.
  double get _hop => _hopT >= _hops * _hopEach
      ? 0
      : sin(pi * (_hopT % _hopEach) / _hopEach).abs() * _hopHigh;

  /// Over the finish line: skid to a stop and hold the last frame.
  void celebrate() {
    if (_pose != SkierPose.finish) {
      _play(SkierPose.finish, SkierMoves.finishStop);
    }
  }

  void _play(
    SkierPose pose,
    SkierMove move, {
    List<(SkierPose, SkierMove)> then = const [],
  }) {
    _setPose(pose);
    _clip = _Clip(move, _sheet);
    _realTime = false;
    _queue
      ..clear()
      ..addAll(then);
  }

  void _setPose(SkierPose pose) {
    _pose = pose;
    _still = null;
    _trick = null;
  }

  // ── Every frame ────────────────────────────────────────────────

  @override
  void update(double dt) {
    super.update(dt);
    dt = min(dt, 1 / 30);
    _t += dt;
    _invincibleLeft = max(0, _invincibleLeft - dt);
    _hopT += dt;
    final wasBuried = _buriedLeft > 0;
    _buriedLeft = max(0, _buriedLeft - dt);
    if (wasBuried && _buriedLeft == 0) _bounce(1, 0.4, 16); // Pop out!
    _tangledLeft = max(0, _tangledLeft - dt);
    _slideLeft = max(0, _slideLeft - dt);

    // Big and chunky: about 80% of a lane wide.
    final w = (game.laneWidth * 0.8).clamp(56.0, 110.0);
    size.setValues(w, w * _gridH / _gridW);
    position.y = game.skierY;

    final targetX = game.laneCenterX(lane);
    if (!_placed) {
      position.x = targetX;
      _placed = true;
    }

    // Smooth slide to the target lane (same speed at any frame rate).
    final previousX = position.x;
    position.x += (targetX - position.x) * (1 - exp(-dt * 10));
    final sidewaysSpeed = dt > 0 ? (position.x - previousX) / dt : 0.0;
    final targetTurn = (sidewaysSpeed / 600).clamp(-1.0, 1.0);
    turn += (targetTurn - turn) * (1 - exp(-dt * 12));

    _updateTurnPose(targetX);
    _clip.ticker.update(_realTime ? dt / max(game.timeScale, 0.05) : dt);
    if (_still == null && _clip.done) _next();

    // The gentle bob: a sway side to side while gliding, and a slight
    // lean into turns.
    final gliding = _pose == SkierPose.glide || _pose == SkierPose.turn;
    _sway = gliding ? sin(_t * 2.2) * 2.2 * (1 - turn.abs()) : 0;
    angle = gliding ? turn * 0.08 + sin(_t * 2.2 + 0.6) * 0.015 : 0;
  }

  /// Shows a turn while sliding to another lane, then goes back to
  /// gliding. A turn can interrupt gliding, landing and fist pumps, but not
  /// jumps, crashes or the finish.
  void _updateTurnPose(double targetX) {
    final moving = (targetX - position.x).abs() > game.laneWidth * 0.08;
    const interruptible = {
      SkierPose.glide,
      SkierPose.turn,
      SkierPose.landing,
      SkierPose.fistPump,
    };
    if (!interruptible.contains(_pose)) return;
    if (moving) {
      final left = targetX < position.x;
      if (_pose != SkierPose.turn) _setPose(SkierPose.turn);
      _queue.clear();
      _still = (left ? SkierMoves.turnLeft : SkierMoves.turnRight).frames.first;
    } else if (_pose == SkierPose.turn) {
      _play(SkierPose.glide, SkierMoves.glide);
    }
  }

  /// The current animation finished: play the next one, or glide. Tricks
  /// and the finish hold their last frame instead.
  void _next() {
    if (_queue.isNotEmpty) {
      final (pose, move) = _queue.removeAt(0);
      _play(pose, move, then: List.of(_queue));
    } else if (_pose != SkierPose.air && _pose != SkierPose.finish) {
      _play(SkierPose.glide, SkierMoves.glide);
    }
  }

  // ── Drawing ────────────────────────────────────────────────────

  @override
  void render(Canvas canvas) {
    final s = gridScale;
    canvas.save();
    canvas.scale(s);

    // The shadow stays on the snow, shrinking as we rise above it.
    final lift = airHeight / s + _hop; // In grid units.
    final shrink = 1 / (1 + lift / 60);
    canvas.drawOval(
      Rect.fromCenter(
        center: const Offset(30, _skiBottom - 6),
        width: 56 * shrink,
        height: 20 * shrink,
      ),
      GameStyle.fill(Scene.snowShadow),
    );

    // Sliding across the ice, or wriggling in the fence.
    final slide = _slideLeft > 0
        ? sin(pi * (1 - _slideLeft / slideTime)) * 26
        : 0.0;
    final wriggle = _tangledLeft > 0 ? sin(_t * 32) * 3 : 0.0;

    // Lift off the snow, a little bigger when high up (nearer the camera).
    canvas.translate(_sway + slide + wriggle, -lift);
    final grow = 1 + lift / 300;
    canvas.translate(30, _skiBottom);
    canvas.scale(grow);
    canvas.translate(-30, -_skiBottom);

    final frame = _sheet.frame(currentFrame);
    final pixels = _helmetSize / _sheet.helmetWidth; // Grid units per px.
    final bob = _pose == SkierPose.glide ? sin(_t * 4.4) * 1.0 : 0.0;
    // Ground poses stand on the ski line; airborne ones are placed by the
    // middle of the body, about where a gliding skier's body is.
    final at = frame.isAirborne
        ? Offset(30, _skiBottom - _glideHeight * pixels * 0.58)
        : Offset(30, _skiBottom + bob);
    // Blink while invincible: faded every other tenth of a second.
    final faded = isInvincible && (_invincibleLeft * 10).floor().isEven;
    _paint.color = Color.fromRGBO(0, 0, 0, faded ? 0.3 : 1);
    frame.render(canvas, at: at, scale: pixels, paint: _paint);
    if (_tangledLeft > 0) _paintFence(canvas);
    canvas.restore();
    // Buried in powder after the faceplant (not during the first moment).
    if (_buriedLeft > 0 && _buriedLeft < buriedTime - 0.12) {
      _paintPowderOn(canvas);
    }
  }

  /// A mound of deep powder over the bottom of the skier (head first in
  /// the snow, skis sticking up).
  void _paintPowderOn(Canvas canvas) {
    final s = gridScale;
    canvas.save();
    canvas.scale(s);
    final mound = Path()
      ..moveTo(-12, _skiBottom + 4)
      ..cubicTo(-10, 70, 10, 58, 22, 64)
      ..cubicTo(28, 52, 44, 54, 48, 64)
      ..cubicTo(60, 60, 74, 72, 72, _skiBottom + 4)
      ..close();
    GameStyle.shape(canvas, mound, Scene.snowHighlight);
    // A few blue shadow puffs on the mound.
    for (final (x, y, r) in [
      (8.0, 84.0, 7.0),
      (36.0, 78.0, 6.0),
      (56.0, 88.0, 6.0),
    ]) {
      canvas.drawCircle(Offset(x, y), r, GameStyle.fill(Scene.snowShade));
    }
    canvas.restore();
  }

  /// Orange safety-fence mesh wrapped round the skier.
  void _paintFence(Canvas canvas) {
    final mesh = Path();
    for (var i = 0; i < 4; i++) {
      final y = 50.0 + i * 12;
      mesh
        ..moveTo(4, y + 6)
        ..quadraticBezierTo(30, y - 6 + (i.isEven ? 4 : -4), 56, y + 4);
    }
    for (var i = 0; i < 5; i++) {
      final x = 10.0 + i * 10;
      mesh
        ..moveTo(x, 46)
        ..lineTo(x + 3, 92);
    }
    canvas.drawPath(mesh, GameStyle.stroke(width: 5));
    canvas.drawPath(mesh, GameStyle.stroke(color: Palette.orange, width: 3));
  }

  /// Height of a gliding frame on the sheet, in pixels.
  double get _glideHeight => _sheet.frame('glide_cycle_1').source.height;
}

/// One animation playing: a Flame [SpriteAnimationTicker] moving through
/// the frames of a [SkierMove].
class _Clip {
  _Clip(this.move, SkierSheet sheet)
    : ticker = sheet
          .animation(move.frames, move.stepTimes, loop: move.loop)
          .createTicker();

  final SkierMove move;
  final SpriteAnimationTicker ticker;

  String get frame => move.frames[ticker.currentIndex];

  /// True once a non-looping animation has shown its last frame.
  bool get done => !move.loop && ticker.done();
}
