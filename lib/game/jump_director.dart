import 'dart:math';

import 'dart:ui' show Offset;

import 'package:flame/components.dart';

import '../logic/app_settings.dart';
import '../logic/jump_round.dart';
import '../logic/reaction.dart';
import '../logic/word_flow.dart';
import '../services/sound_effects.dart';
import 'components/confetti.dart';
import 'components/fireworks.dart';
import 'components/flying_letters.dart';
import 'components/jump_ramp.dart';
import 'components/landing.dart';
import 'components/snowflakes.dart';
import 'debug_tweaks.dart';
import 'game_settings.dart';
import 'landing_sheet.dart';
import 'components/popup_text.dart';
import 'components/ridge.dart';
import 'ski_game.dart';
import 'skier_moves.dart';
import 'theme.dart';

/// Where we are in a jump.
enum JumpStage {
  /// No jumps on the slope.
  none,

  /// The ridge and jumps are on their way.
  approaching,

  /// Riding up the ramp.
  onRamp,

  /// In the air.
  airborne,

  /// Back on the snow (cleanly or in a heap).
  landed,
}

/// Runs each jump from start to finish:
///  1. places the ridge, the ramps and their signs far up the slope
///  2. lifts the skier up the ramp
///  3. at takeoff, decides the landing from the lane the skier chose and
///     creates it, hidden in the mist; the jump's letters fly into the word
///  4. in the air: slow motion, the letters land in the gap (right or
///     wrong), a trick if right (picked by the streak); the mist lifts and
///     the camera pans down so the landing comes into view
///  5. on touchdown: a clean landing and a speed boost, or a wipeout, the
///     right letters shown and the word said; then the next word (or the
///     finish line, after the course's last word)
///
/// It decides *what* happens; the components only draw it.
class JumpDirector extends Component with HasGameReference<SkiGame> {
  JumpDirector({Random? random}) : _random = random ?? Random();

  final Random _random;

  /// Game seconds in the air for this jump (before slow motion stretches
  /// it): longer the faster we take off (set at takeoff, see
  /// [GameSettings.airTimeSlow] and [GameSettings.airTimeFast]).
  double airTime = GameSettings.airTimeSlow;

  /// How far this jump goes, in feet (set at takeoff).
  int jumpFeet = 0;

  /// Bonus snowflakes earned in the air, handed out on landing.
  int _bonusOnLanding = 0;

  /// Extra height at the top of the jump, in world pixels.
  static const double airLift = 75;

  /// A super trick goes this much higher.
  static const double superLift = 1.6;

  /// The bonus jump (after a perfect run) goes this much higher than a
  /// normal one, and stays up [bonusAirScale] times as long.
  static const double bonusLift = 2.6, bonusAirScale = 1.35;

  /// On the bonus jump, the trick buttons appear this far through the
  /// time in the air (0 = takeoff, 1 = touchdown), near the top.
  static const double choiceAt = 0.42;

  /// How fast game time runs while the trick buttons are up: almost
  /// still, so the skier hangs in the air.
  static const double choiceSlowMotion = 0.04;

  /// How fast game time runs while the picked trick plays at the top:
  /// almost still. (The skier's trick runs on real time, so it plays at
  /// full speed.)
  static const double performSlowMotion = 0.05;

  /// Slowest the game gets at the top of the jump (1 = normal).
  static const double slowMotion = 0.3;

  /// Game seconds for the letters to fly from the sign into the word.
  static const double letterFlight = 0.3;

  /// After a clean landing: how fast we go, and for how long (seconds).
  static const double boostSpeed = 1.2, boostTime = 2.0;

  /// After a wipeout: how fast we go once back up, and for how long
  /// (seconds, counted from touchdown).
  static const double recoverSpeed = 0.7, recoverTime = 3.2;

  /// Seconds from touchdown to the next word, at the least. With a voice
  /// (a [WordFlow]), the next word also waits until the last one has
  /// been held on its sign and cleared away.
  static const double nextWordAfterClean = 1.3, nextWordAfterWipeout = 2.0;

  /// Speed (compared with normal) the instant the skier lands in a hazard.
  static const double hazardSpeed = 0.2;

  /// Seconds after a wipeout touchdown before the right spelling shows.
  static const double correctionAfter = 0.9;

  /// If a word still hasn't cleared this long after touchdown, something
  /// is stuck: clear it so the run carries on.
  static const double stuckAfter = 12;

  JumpStage stage = JumpStage.none;
  JumpRound? round;

  /// World z of the bottom of the ramps.
  double? baseZ;

  /// The option the skier chose at takeoff (null = a lane with no jump).
  JumpOption? chosen;

  /// Whether the last landing was clean (null before any landing).
  bool? lastLandingClean;

  /// How fast game time runs: below 1 during slow motion.
  double timeScale = 1;

  /// How far the camera has panned down, in screen pixels.
  double cameraPan = 0;

  /// While in the air, speed is held steady at this value.
  double? speedHold;

  Ridge? _ridge;
  final List<JumpLetters> _signs = [];
  bool _superTrick = false;
  Trick? _trick;
  double _airTime = 0;
  double _afterLanding = 0;
  bool _lettersLanded = false;
  bool _correctionStarted = false;

  double _effectSpeed = 1;
  double _effectLeft = 0;

  /// This jump is the bonus word's.
  bool _bonusJump = false;

  /// The bonus word has been started (there's only one a run).
  bool _bonusDone = false;

  /// The bonus word was right: the trick buttons come up near the top.
  bool _choicePending = false;

  /// The trick buttons are up, and how long they've been up (real
  /// seconds).
  bool _choosing = false;
  double _choiceWait = 0;

  /// The picked trick is playing at the top, and for how long (real
  /// seconds).
  bool _performing = false;
  double _performWait = 0;

  /// Whether the skier is hanging at the top doing the picked trick.
  bool get performingTrick => _performing;

  /// The bonus jump has taken off: the rest of the run is a victory lap,
  /// with no more obstacles.
  bool victoryLap = false;

  /// Whether the player is picking a trick right now.
  bool get choosingTrick => _choosing;

  /// After landing, a short speed boost (clean) or slow-down (wipeout).
  /// Null when there's no such effect.
  double? get speedAfterLanding => _effectLeft > 0 ? _effectSpeed : null;

  double get _rampDepth => game.pixelsToDepth(JumpSize.length);

  /// World z of the ramp lips and the ridge crest.
  double? get crestZ => baseZ == null ? null : baseZ! + _rampDepth;

  /// Depth of the bottom of the ramps (1 = at the skier).
  double? get roundDepth => baseZ == null ? null : baseZ! - game.traveled;

  /// Nothing may be placed beyond this z while the landing is a secret.
  double? get sceneryLimitZ =>
      (stage == JumpStage.approaching || stage == JumpStage.onRamp)
      ? crestZ! - game.pixelsToDepth(15)
      : null;

  /// The player can change lanes unless they're on the ramp, in the air,
  /// or picking themselves up after a wipeout.
  bool get canSteer =>
      (stage == JumpStage.none ||
          stage == JumpStage.approaching ||
          stage == JumpStage.landed) &&
      !game.skier.isWipingOut;

  /// Places the ridge, ramps and signs for [newRound] at world z [z].
  void startRound(JumpRound newRound, double z) {
    round = newRound;
    baseZ = z;
    chosen = null;
    stage = JumpStage.approaching;

    final layer = game.sceneryLayer;
    _ridge = Ridge(baseZ: z, crestZ: crestZ!, height: JumpSize.lipHeight);
    layer.add(_ridge!);
    _signs.clear();
    for (final (i, option) in newRound.options.indexed) {
      final sign = JumpLetters(option: option, lipZ: crestZ!, delay: i * 0.18);
      layer.add(JumpRamp(option: option, worldZ: z));
      _signs.add(sign);
      game.world.add(sign);
    }
    // Safety net: a lane with no jump gets a snow fence.
    for (final lane in newRound.closedLanes) {
      layer.add(SnowFence(lane: lane, worldZ: crestZ!));
    }
  }

  /// From this depth on, the skier can't be in (or steer into) a lane
  /// with no jump: about the start of the runway.
  static const double closedFromDepth = 1.6;

  /// Whether [lane] is closed right now (no jump in it, and the jumps are
  /// close). Only ever true for a word with fewer than 3 options.
  bool laneClosed(int lane) {
    final r = round, d = roundDepth;
    if (r == null || d == null || !r.closedLanes.contains(lane)) return false;
    return (stage == JumpStage.approaching || stage == JumpStage.onRamp) &&
        d <= closedFromDepth;
  }

  /// If the skier is in a closed lane, slide them to the nearest jump.
  void _keepOutOfClosedLanes() {
    final skier = game.skier;
    if (laneClosed(skier.lane)) skier.lane = round!.nearestOpenLane(skier.lane);
  }

  @override
  void update(double dt) {
    super.update(dt);
    _effectLeft = max(0, _effectLeft - dt);
    switch (stage) {
      case JumpStage.none:
        break;
      case JumpStage.approaching:
      case JumpStage.onRamp:
        _ride();
      case JumpStage.airborne:
        _fly(dt);
      case JumpStage.landed:
        _afterLanding += dt;
        _afterTouchdown();
    }
  }

  /// Back on the snow. After a wipeout, show the right spelling while
  /// picking ourselves up. Then, once the word has been held and cleared
  /// (RESULT, then CLEAR), the next word, the finish line, or the end of
  /// the run.
  void _afterTouchdown() {
    final flow = game.wordFlow;
    final clean = lastLandingClean!;
    if (!clean && !_correctionStarted && _afterLanding >= correctionAfter) {
      _correctionStarted = true;
      flow?.showCorrection();
    }

    final soonest = clean ? nextWordAfterClean : nextWordAfterWipeout;
    if (_afterLanding < soonest) return;
    if (flow != null && flow.phase != JumpPhase.idle) {
      if (_afterLanding > stuckAfter) flow.forceClear();
      return; // Still showing the result, or fading out.
    }
    // Out of lives ends the run early, even on the last word.
    if (!clean && game.stats.outOfLives) {
      _endRun();
    } else {
      _nextWordOrFinish();
    }
  }

  /// Out of lives: no more words. The screen shows the results.
  void _endRun() {
    stage = JumpStage.none;
    round = null;
    baseZ = null;
    game.stats.endRun();
  }

  /// The next word, or the finish line if that was the course's last.
  void _nextWordOrFinish() {
    stage = JumpStage.none;
    round = null;
    baseZ = null;
    final flow = game.wordFlow;
    if (!game.stats.courseComplete) {
      flow?.startJump();
    } else if (flow != null && game.stats.perfectRun && !_bonusDone) {
      _bonusDone = true;
      _cheerPerfectRun();
      flow.startBonus(flow.manager.bonusWord());
    } else {
      game.finish.start();
    }
  }

  /// Every word right: a cheer before the bonus word.
  void _cheerPerfectRun() {
    final skier = game.skier;
    game.wordFlow?.sounds.cheer();
    game.reaction.flash(Mood.celebrating, seconds: 3);
    game.world.add(
      PopupText(
        'PERFECT RUN!',
        at: Offset(skier.x, skier.y - skier.size.y * 2.4),
        color: Palette.yellow,
        big: true,
        bouncy: true,
      ),
    );
  }

  /// Approaching and climbing the ramp.
  void _ride() {
    final d = roundDepth!;
    _keepOutOfClosedLanes();
    if (d > 1) return;
    stage = JumpStage.onRamp;
    final climbed = ((1 - d) / _rampDepth).clamp(0.0, 1.0);
    game.skier.airHeight = JumpSize.lipHeight * climbed;
    game.skier.crouch(climbed);
    if (climbed >= 1) _takeOff();
  }

  void _takeOff() {
    stage = JumpStage.airborne;
    _airTime = 0;
    speedHold = game.speedFactor;

    // Never take off in a lane with no jump (and so never count it as
    // wrong): move to the nearest jump first.
    game.skier.lane = round!.nearestOpenLane(game.skier.lane);
    final lane = game.skier.lane;
    chosen = round!.options.where((o) => o.lane == lane).firstOrNull;
    _lettersLanded = false;
    _correctionStarted = false;
    final correct = chosen?.isCorrect ?? false;
    _bonusJump = game.wordFlow?.isBonus ?? false;
    _choicePending = false;
    _choosing = false;
    _performing = false;
    if (_bonusJump) {
      victoryLap = true;
      game.obstacles.clearAhead();
    }
    _superTrick = correct && (_bonusJump || game.stats.nextIsSuperTrick);
    // The trick for the streak this answer will make (if it's right). On
    // the bonus jump the player picks it instead, near the top.
    _trick = correct && !_bonusJump
        ? Trick.forStreak(
            game.stats.streak + 1,
            _random,
            signature: AppSettings.character.tricks,
          )
        : null;
    game.skier.takeOff();
    game.wordFlow?.sounds.takeoff();
    _bonusOnLanding = 0;

    // The chosen letters leave their sign and fly into the word.
    game.wordFlow?.chooseLetters(chosen?.letters);
    final sign = _signs.where((s) => s.option == chosen).firstOrNull;
    final spot = sign?.labelSpot;
    if (sign != null && spot != null) {
      sign.lettersTaken = true;
      game.world.add(
        FlyingLetters(
          letters: sign.option.letters,
          from: spot.center,
          fromFontSize: spot.fontSize,
          duration: letterFlight,
          bounceOff: !correct,
        ),
      );
    }

    // Faster takeoff, longer jump: more time in the air, and further.
    final speedUp = ((game.normalSpeed - 1) / (GameSettings.topSpeed - 1))
        .clamp(0.0, 1.0);
    airTime =
        (GameSettings.airTimeSlow +
            (GameSettings.airTimeFast - GameSettings.airTimeSlow) * speedUp) *
        (_bonusJump ? bonusAirScale : 1);
    jumpFeet = (GameSettings.feetPerJumpUnit * game.currentSpeed * airTime)
        .round();

    // Work out where we'll touch down, and build that landing now (still
    // hidden behind the ridge and its mist).
    final landingZ = game.traveled + 1 + game.depthSpeed * airTime;
    _buildLanding(correct, lane, landingZ);
  }

  /// What the skier is landing in (null before the first takeoff).
  LandingKind? landingKind;

  /// One big landing: a good run after a right answer (the flags one only
  /// in the middle lane), or a random hazard (never the same as last
  /// time) after a wrong one.
  void _buildLanding(bool correct, int lane, double landingZ) {
    final kind = LandingKind.next(
      good: correct,
      last: landingKind,
      random: _random,
      lane: lane,
    );
    landingKind = kind;
    final sheet = LandingSheet.loaded;
    if (sheet == null) return; // (Pictures not loaded: nothing to draw.)
    game.sceneryLayer.add(
      LandingPatch.forLane(game, sheet, kind, lane, landingZ),
    );
  }

  /// In the air: the arc, slow motion, the reveal and the camera pan.
  void _fly(double dt) {
    // Picking a trick: hang in the air (nearly still) until one is
    // picked, or pick one after a few seconds.
    if (_choosing) {
      timeScale = choiceSlowMotion;
      _choiceWait += dt / choiceSlowMotion;
      if (_choiceWait >= GameSettings.trickChoiceSeconds) {
        final choices = game.trickChoices.value ?? bonusChoices;
        pickTrick(choices[_random.nextInt(choices.length)]);
      }
      return;
    }
    // The picked trick: hang a little longer, so it has time to show.
    if (_performing) {
      timeScale = performSlowMotion;
      _performWait += dt / performSlowMotion;
      if (_performWait >= GameSettings.trickHangSeconds) _performing = false;
      return;
    }

    _airTime += dt;
    final u = (_airTime / airTime).clamp(0.0, 1.0);

    // Height: from the lip, up and over, down to the snow.
    final lift =
        airLift *
        (_bonusJump
            ? bonusLift
            : _superTrick
            ? superLift
            : 1);
    game.skier.airHeight =
        JumpSize.lipHeight * (1 - u) + 4 * lift * u * (1 - u);

    // Slow motion around the top of the jump.
    timeScale = _timeScaleAt(u);

    // The mist lifts and the camera pans down to show the landing
    // (timings from the debug panel).
    final revealFrom = DebugTweaks.landingRevealStart.value / 100;
    final revealFor = max(0.05, DebugTweaks.landingRevealLength.value / 100);
    _ridge?.reveal = _smooth((u - revealFrom) / revealFor);
    cameraPan =
        game.size.y * DebugTweaks.cameraPanPercent.value / 100 * sin(pi * u);

    // The signs fade away as we leave the lip.
    for (final sign in _signs) {
      sign.opacity = 1 - _smooth(u / 0.2);
    }

    // The letters reach the gap: right or wrong?
    if (!_lettersLanded && _airTime >= letterFlight) _lettersArrive();

    // The bonus word was right: near the top, up come the trick buttons.
    if (_choicePending && u >= choiceAt) {
      _choicePending = false;
      _choosing = true;
      _choiceWait = 0;
      timeScale = choiceSlowMotion;
      game.trickChoices.value = bonusChoices;
      return;
    }

    if (u >= 1) _land();
  }

  /// How fast time runs at [u] of the way through the air (0 = takeoff,
  /// 1 = touchdown): it slows down to [slowMotion] near the top, then
  /// speeds back up before the landing.
  static double _timeScaleAt(double u) => u < 0.12
      ? _mix(1, slowMotion, _smooth(u / 0.12))
      : u < 0.55
      ? slowMotion
      : _mix(slowMotion, 1, _smooth((u - 0.55) / 0.2));

  /// Real (on-screen) seconds between two moments in the air, given in
  /// game seconds. Slow motion makes this longer than [to] - [from].
  double _realSeconds(double from, double to) {
    const step = 1 / 240;
    var real = 0.0;
    for (var g = from; g < to; g += step) {
      real += min(step, to - g) / _timeScaleAt(g / airTime);
    }
    return real;
  }

  /// The tricks to pick from on the bonus jump, for the character now.
  List<Trick> get bonusChoices =>
      Trick.bonusChoices(signature: AppSettings.character.tricks);

  /// The player picked [trick] on the bonus jump: it fills the rest of
  /// the time in the air.
  void pickTrick(Trick trick) {
    if (!_choosing) return;
    _choosing = false;
    _trick = trick;
    game.trickChoices.value = null;
    // It plays while hanging at the top, then all the way down.
    _performing = true;
    _performWait = 0;
    timeScale = performSlowMotion;
    final realLeft = _realSeconds(_airTime, airTime * 0.96);
    game.skier.startTrick(
      trick,
      GameSettings.trickHangSeconds + max(0.1, realLeft),
    );
    game.stats.recordTrick(trick);
    game.wordFlow?.sounds.swoosh();
    // Fireworks, and the crowd goes wild, all the way to the finish.
    game.world.add(Fireworks(random: _random));
    // Its name, big, on the snow below the skier (where the buttons
    // were), held up while the trick plays.
    final skier = game.skier;
    game.world.add(
      PopupText(
        trick.name,
        at: Offset(
          game.size.x / 2,
          skier.y - skier.airHeight + skier.size.y * 0.45,
        ),
        color: Palette.yellow,
        bouncy: true,
        fontSize: 46,
        realTime: true,
        lifeSeconds: GameSettings.trickHangSeconds + 1.2,
      ),
    );
  }

  void _land() {
    final clean = chosen?.isCorrect ?? false;
    lastLandingClean = clean;
    stage = JumpStage.landed;
    _afterLanding = 0;
    timeScale = 1;
    cameraPan = 0;
    speedHold = null;
    _ridge?.reveal = 1;

    final skier = game.skier;
    skier.airHeight = 0;
    if (!_lettersLanded) _lettersArrive();
    if (clean) {
      game.wordFlow?.holdCorrect(); // Keep the green word up, then clear.
      game.wordFlow?.sounds.correct(); // Yay! And sparkles.
      skier.land(big: _superTrick); // Landing, then the fist pump.
      game.spray.burst(
        skier.skiTail,
        count: _superTrick ? 40 : 14,
        power: _superTrick ? 1.2 : 0.6,
      );
      game.world.add(
        SparkleBurst(
          at: Offset(skier.x, skier.y - skier.size.y * 0.15),
          size: skier.size.x * 0.22,
          count: 12,
        ),
      );
      _effectSpeed = boostSpeed;
      _effectLeft = boostTime;
      // The bonus jump: confetti and a cheer, too.
      if (_bonusJump) {
        game.wordFlow?.sounds.cheer();
        game.wordFlow?.shout(); // "What a jump!"
        game.world.add(
          Confetti(
            bursts: [Offset(skier.x, skier.y - skier.size.y * 0.6)],
            random: _random,
          ),
        );
      }
      // Bonus snowflakes, bursting out of the skier and flying to the
      // counter.
      final bonus = _bonusOnLanding;
      _bonusOnLanding = 0;
      if (bonus > 0) {
        game.stats.earnSnowflakes(bonus, jumpBonus: true);
        game.snowflakes.bonusBurst(
          bonus,
          Offset(skier.x, skier.y - skier.size.y * 0.9),
        );
      }
      // How far that was.
      game.stats.recordJump(jumpFeet);
      game.world.add(
        PopupText(
          '$jumpFeet ft!',
          at: Offset(skier.x, skier.y - skier.size.y * 1.9),
          color: Palette.skyLight,
          bouncy: true,
        ),
      );
    } else {
      _hazardLanding(landingKind ?? LandingKind.moguls);
      // Missing the bonus word costs nothing: no life lost.
      if (!_bonusJump) game.stats.recordWipeout();
      game.reaction.flash(Mood.dizzy, seconds: 3.5);
      _effectSpeed = recoverSpeed;
      _effectLeft = recoverTime;
    }
  }

  /// Landed in a hazard: the skier's reaction, its sound, and what flies.
  void _hazardLanding(LandingKind kind) {
    final skier = game.skier;
    skier.hazardLanding(kind);
    // A crash is a sudden stop: the reaction plays out on the patch.
    game.speedFactor = min(game.speedFactor, hazardSpeed);
    final sound = kind.sound;
    // A soft bonk and a snowy poof, then the hazard's own sound (if it
    // has one: powder's own sound is the poof).
    game.wordFlow?.sounds.wipeout(poof: sound != HazardSound.poof);
    if (sound != null) game.wordFlow?.sounds.hazard(sound);
    final feet = skier.skiTail;
    final body = Offset(skier.x, skier.y - skier.size.y * 0.3);
    switch (kind) {
      case LandingKind.powder:
        game.spray.burst(feet, count: 60, power: 1.8); // Poof!
      case LandingKind.bushes:
        game.spray.burst(feet, count: 30, power: 1.4);
        game.world.add(LeafBurst(at: body, size: skier.size.x * 0.16));
      case LandingKind.hay:
        game.spray.burst(feet, count: 12, power: 0.8);
        game.world.add(
          LeafBurst(
            at: body,
            size: skier.size.x * 0.13,
            colors: const [Palette.yellow, Palette.orange, Palette.wood],
            count: 12,
          ),
        );
      case LandingKind.pond:
        game.spray.burst(feet, count: 16, power: 0.9);
      case _:
        game.spray.burst(feet, count: 35, power: 1.4);
    }
  }

  /// The flying letters reach the gap: judge them. Right: score, start
  /// the trick and show its name. Wrong: flail.
  void _lettersArrive() {
    _lettersLanded = true;
    game.wordFlow?.landLetters();
    final skier = game.skier;
    final trick = _trick;
    final correct = chosen?.isCorrect ?? false;
    if (_bonusJump) game.stats.recordBonusWord(correct: correct);
    if (correct && _bonusJump) {
      // The bonus word! Points now, snowflakes on landing, and the trick
      // buttons near the top of the jump.
      _choicePending = true;
      _bonusOnLanding = GameSettings.bonusWordSnowflakes;
      game.reaction.flash(Mood.celebrating, seconds: 4);
      game.world.add(
        // Beside the skier, not over them, and gone on the clock (game
        // time nearly stops for the trick), so it never hides the trick.
        PopupText(
          '+${game.stats.bonusPoints}',
          at: Offset(
            skier.x + (skier.x < game.size.x / 2 ? 1 : -1) * skier.size.x * 1.2,
            skier.y - skier.airHeight - skier.size.y * 0.5,
          ),
          realTime: true,
        ),
      );
      return;
    }
    if (!correct || trick == null) {
      // Wrong letters bonk off the word (see FlyingLetters).
      if (chosen != null) game.wordFlow?.sounds.bonk();
      skier.flail();
      return;
    }

    // The trick fills the rest of the time in the air, finishing just
    // before touchdown. It is timed in real seconds, so every frame stays
    // on screen evenly even while slow motion speeds up and slows down.
    final realLeft = _realSeconds(_airTime, airTime * 0.96);
    skier.startTrick(trick, max(0.1, realLeft));

    final points = game.stats.recordCorrect();
    game.stats.recordTrick(trick);

    // Bonus snowflakes come on landing (so they don't hide the trick).
    _bonusOnLanding = game.stats.jumpBonus;
    game.reaction.flash(
      game.stats.streak >= game.stats.superTrickStreak
          ? Mood.celebrating
          : Mood.excited,
      seconds: 3,
    );
    final above = Offset(skier.x, skier.y - skier.size.y * 2.7);
    game.world.add(PopupText('+$points', at: above));
    game.world.add(
      PopupText(
        trick.name,
        at: above + const Offset(0, -50),
        color: trick.isSuper ? Palette.red : Palette.yellow,
        big: true,
        bouncy: true,
      ),
    );
  }

  static double _smooth(double t) {
    final x = t.clamp(0.0, 1.0);
    return x * x * (3 - 2 * x);
  }

  static double _mix(double a, double b, double t) => a + (b - a) * t;
}
