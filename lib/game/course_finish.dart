import 'dart:async';
import 'dart:math';
import 'dart:ui' show Offset;

import 'package:flame/components.dart';

import 'components/confetti.dart';
import 'components/finish_line.dart';
import '../logic/reaction.dart';
import 'ski_game.dart';

/// Where we are in finishing the course.
enum FinishStage {
  /// Still spelling words.
  notStarted,

  /// The finish arch is on its way down the slope.
  approaching,

  /// Through the arch: confetti, cheering and a celebration pose.
  celebrating,

  /// The results are showing.
  done,
}

/// Runs the end of a course, after the last word:
///  1. clears the word away and places the finish arch just out of sight
///     up the slope (nothing else is placed near it, so the crowd has room)
///  2. when the skier reaches the arch: confetti, a crowd cheer, and the
///     skier throws their arms up
///  3. after [celebrateTime] seconds, ends the run so the results show
///
/// Like the jump director, it decides *what* happens; the components only
/// draw it.
class CourseFinish extends Component with HasGameReference<SkiGame> {
  CourseFinish({Random? random}) : _random = random ?? Random();

  final Random _random;

  /// Seconds from crossing the line to the results appearing.
  static const double celebrateTime = 2.6;

  /// How fast the skier glides once over the line (1 = normal).
  static const double glideSpeed = 0.45;

  /// Scenery is kept away from this many world pixels before the arch
  /// (where the crowd stands) and after it.
  static const double clearBefore = 240, clearAfter = 60;

  FinishStage stage = FinishStage.notStarted;

  /// World z of the finish line, once it's been placed.
  double? finishZ;

  double _sinceCrossing = 0;

  bool get started => stage != FinishStage.notStarted;

  /// The bonus word was right: a gold CHAMPION! arch and a fanfare.
  bool get champion => game.stats.bonusWordRight == true;

  /// True once the skier has gone through the arch.
  bool get crossed =>
      stage == FinishStage.celebrating || stage == FinishStage.done;

  /// A group of scenery can spread this many world pixels up the slope
  /// from where it starts.
  static const double groupSpread = 75;

  /// Whether a group of scenery starting at world [z] would reach into the
  /// clear space around the arch.
  bool blocksScenery(double z) {
    final f = finishZ;
    if (f == null) return false;
    final spread = game.pixelsToDepth(groupSpread);
    return z + spread > f - game.pixelsToDepth(clearBefore) &&
        z < f + game.pixelsToDepth(clearAfter);
  }

  /// Whether a single piece of scenery at world [z] is in the clear space.
  bool inClearSpace(double z) {
    final f = finishZ;
    if (f == null) return false;
    return z > f - game.pixelsToDepth(clearBefore) &&
        z < f + game.pixelsToDepth(clearAfter);
  }

  /// The last word is done: bring on the finish line.
  void start() {
    if (started) return;
    stage = FinishStage.approaching;
    game.wordFlow?.endCourse();

    // Just out of sight, and far enough up that no scenery has been
    // placed in the clear space before it yet. (Groups of scenery start up
    // to 0.12 past the top of the screen, and spread a little further.)
    final z =
        game.traveled +
        game.farDepth +
        0.13 +
        game.pixelsToDepth(groupSpread + clearBefore);
    finishZ = z;
    game.sceneryLayer.add(FinishStripe(worldZ: z));
    game.world.add(FinishArch(worldZ: z, champion: champion, random: _random));
  }

  @override
  void update(double dt) {
    super.update(dt);
    switch (stage) {
      case FinishStage.notStarted:
      case FinishStage.done:
        break;
      case FinishStage.approaching:
        if (finishZ! - game.traveled <= 1) _cross();
      case FinishStage.celebrating:
        _sinceCrossing += dt;
        if (_sinceCrossing >= celebrateTime) {
          stage = FinishStage.done;
          game.stats.endRun();
        }
    }
  }

  /// Through the arch!
  void _cross() {
    stage = FinishStage.celebrating;
    _sinceCrossing = 0;
    game.skier.celebrate();
    game.reaction.hold(Mood.celebrating);
    final sounds = game.wordFlow?.sounds;
    if (sounds != null) unawaited(sounds.cheer());
    if (sounds != null && champion) unawaited(sounds.finishFanfare());

    // Confetti bursts from the top of each post.
    final postX = game.pisteHalfWidth + 18;
    final top = game.skierY - FinishArch.bannerTop;
    game.world.add(
      Confetti(
        bursts: [
          Offset(game.screenX(-postX, 1), top),
          Offset(game.screenX(postX, 1), top),
        ],
        perBurst: champion ? 90 : 60,
        showerTime: champion ? 3.2 : 2.2,
        random: _random,
      ),
    );
  }
}
