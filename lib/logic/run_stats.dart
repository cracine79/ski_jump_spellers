import '../game/skier_moves.dart';
import 'trick_log.dart';

import 'dart:math';

import 'package:flutter/foundation.dart';

import '../game/game_settings.dart';

/// The score sheet for one run: lives, score, streak, pace and how far
/// through the course we are.
///
/// No graphics here: the game tells it what happened ("right answer",
/// "wipeout") and the on-screen counters listen to it (it's a
/// [ChangeNotifier]) and redraw.
class RunStats extends ChangeNotifier {
  RunStats({
    this.courseLength = GameSettings.wordsPerCourse,
    this.startingLives = GameSettings.startingLives,
    this.pointsPerWord = GameSettings.pointsPerWord,
    this.pointsPerSnowflake = GameSettings.pointsPerSnowflake,
    this.snowflakeBonus = GameSettings.snowflakeBonus,
    this.snowflakeBonusPerStreak = GameSettings.snowflakeBonusPerStreak,
    this.streakBonusStep = GameSettings.streakBonusStep,
    this.maxStreakBonus = GameSettings.maxStreakBonus,
    this.superTrickStreak = GameSettings.superTrickStreak,
    this.bonusWordPoints = GameSettings.bonusWordPoints,
    this.startPace = GameSettings.startPace,
    this.minPace = GameSettings.minPace,
    this.maxPace = GameSettings.maxPace,
    this.paceUpPerCorrect = GameSettings.paceUpPerCorrect,
    this.paceDownPerWipeout = GameSettings.paceDownPerWipeout,
  }) : assert(courseLength > 0),
       _lives = startingLives,
       _pace = startPace;

  /// Words in this course.
  final int courseLength;
  final int startingLives;
  final int pointsPerWord;
  final int pointsPerSnowflake;
  final int snowflakeBonus, snowflakeBonusPerStreak;
  final int streakBonusStep;
  final int maxStreakBonus;
  final int superTrickStreak;
  final int bonusWordPoints;
  final double startPace, minPace, maxPace;
  final double paceUpPerCorrect, paceDownPerWipeout;

  int _lives;
  int get lives => _lives;

  /// Points from spelling: right answers and their streak bonus. (The
  /// stars are worked out from this.)
  int _score = 0;
  int get score => _score;

  /// Slope snowflakes picked up and still kept (snowflakes lost in a
  /// crash come off; jump bonuses don't count).
  int get slopeSnowflakesKept => max(0, _snowflakesEarned - _bonusSnowflakes);

  /// Points from snowflakes: [pointsPerSnowflake] for each slope
  /// snowflake kept.
  int get snowflakePoints => slopeSnowflakesKept * pointsPerSnowflake;

  /// The run's score, shown at the top and on the high score boards:
  /// spelling points plus snowflake points.
  int get totalScore => _score + snowflakePoints + bonusPoints;

  /// Snowflakes earned this run: picked up on the slope, plus bonuses
  /// for right jumps. This is the number that gets saved.
  int _snowflakesEarned = 0;
  int get snowflakesEarned => _snowflakesEarned;

  /// Snowflakes that have reached the counter at the top of the screen.
  /// Each one flies up there after it's earned, so this catches up with
  /// [snowflakesEarned] a moment later. This is the number shown.
  int _snowflakes = 0;
  int get snowflakes => _snowflakes;

  /// Bonus snowflakes for the right jump just recorded: the base bonus
  /// plus a little more for each answer in the streak (including it).
  int get jumpBonus => snowflakeBonus + snowflakeBonusPerStreak * _streak;

  /// Bonus snowflakes earned for right jumps this run (part of
  /// [snowflakesEarned]).
  int _bonusSnowflakes = 0;
  int get bonusSnowflakes => _bonusSnowflakes;

  /// [count] snowflakes earned (they're on their way to the counter):
  /// picked up, or a [jumpBonus] for a right jump.
  void earnSnowflakes(int count, {bool jumpBonus = false}) {
    _snowflakesEarned += count;
    if (jumpBonus) _bonusSnowflakes += count;
    notifyListeners();
  }

  /// How many snowflakes a hit costs: [percent] of this run's, at least
  /// [min] and at most [max], and never more than there are.
  static int snowflakeLoss(
    int earned, {
    int percent = GameSettings.snowflakeLossPercent,
    int min = GameSettings.snowflakeLossMin,
    int max = GameSettings.snowflakeLossMax,
  }) {
    if (percent <= 0) return 0;
    final share = (earned * percent / 100).round().clamp(min, max);
    return share > earned ? earned : share;
  }

  /// Hit an obstacle: lose [count] of this run's snowflakes. (Lives and
  /// the streak are left alone. The saved lifetime total isn't touched:
  /// this run just adds less to it.)
  void loseSnowflakes(int count) {
    _snowflakesEarned = max(0, _snowflakesEarned - count);
    _snowflakes = min(_snowflakesEarned, max(0, _snowflakes - count));
    notifyListeners();
  }

  /// Obstacles bumped into this run.
  int _obstaclesHit = 0;
  int get obstaclesHit => _obstaclesHit;

  /// Bumped into an obstacle.
  void recordHit() => _obstaclesHit++;

  /// The tricks done this run (see [TrickBook.keyOf]), and how many of
  /// them were super tricks.
  Set<String> get tricksLanded => Set.unmodifiable(_tricksLanded);
  final Set<String> _tricksLanded = {};
  int get superTricks => _superTricks;
  int _superTricks = 0;

  void recordTrick(Trick trick) {
    _tricksLanded.add(TrickBook.keyOf(trick));
    if (trick.isSuper) _superTricks++;
  }

  /// Snowflakes that reached the skier on the slope this run, picked up
  /// or missed (the most that could have been picked up). For the stars.
  int _snowflakesOffered = 0;
  int get snowflakesOffered => _snowflakesOffered;

  /// A snowflake on the slope reached the skier (picked up or not).
  void offerSnowflake() => _snowflakesOffered++;

  /// Snowflakes on the slope that went past the skier this run.
  int _snowflakesMissed = 0;
  int get snowflakesMissed => _snowflakesMissed;

  /// A snowflake on the slope went past without being picked up.
  void missSnowflake() => _snowflakesMissed++;

  /// The score if every word in the course is spelled right.
  int get perfectScore {
    var total = 0;
    for (var streak = 0; streak < courseLength; streak++) {
      total += pointsPerWord + min(maxStreakBonus, streakBonusStep * streak);
    }
    return total;
  }

  /// [count] snowflakes reached the counter.
  void snowflakesArrived(int count) {
    _snowflakes = min(_snowflakesEarned, _snowflakes + count);
    notifyListeners();
  }

  /// Right answers in a row.
  int _streak = 0;
  int get streak => _streak;

  int _bestStreak = 0;
  int get bestStreak => _bestStreak;

  int _wordsRight = 0;
  int get wordsRight => _wordsRight;

  int _wordsTried = 0;

  /// Words answered so far (right or wrong): how far along the course.
  int get wordsTried => _wordsTried;

  /// How far along the course, from 0 (start) to 1 (finish line).
  double get progress => min(1.0, _wordsTried / courseLength);

  /// True once every word in the course has been answered.
  bool get courseComplete => _wordsTried >= courseLength;

  /// Every word in the course answered, and every one right: the bonus
  /// word comes next.
  bool get perfectRun => courseComplete && _wordsRight >= courseLength;

  bool? _bonusWordRight;

  /// How the bonus word went: null if there wasn't one (yet).
  bool? get bonusWordRight => _bonusWordRight;

  /// Points for the bonus word (part of [totalScore], not of [score], so
  /// the stars are the same with or without it).
  int get bonusPoints => _bonusWordRight == true ? bonusWordPoints : 0;

  /// The bonus word was answered. Lives, streak and the course aren't
  /// touched: missing it costs nothing.
  void recordBonusWord({required bool correct}) {
    _bonusWordRight = correct;
    notifyListeners();
  }

  double _pace;

  /// How fast the slope goes compared with normal (1.0).
  double get pace => _pace;

  bool _ended = false;

  /// True once the run is over: the results are showing.
  bool get ended => _ended;

  /// True if the run ended by crossing the finish line (not by running out
  /// of lives).
  bool get finishedCourse => _ended && !outOfLives;

  bool get outOfLives => _lives <= 0;

  /// Points the next right answer would score, with the streak bonus.
  int get nextPoints =>
      pointsPerWord + min(maxStreakBonus, streakBonusStep * _streak);

  /// Whether the next right answer makes a super-trick streak (5 or more
  /// in a row).
  bool get nextIsSuperTrick => _streak + 1 >= superTrickStreak;

  /// A right answer: points (with streak bonus), streak up, a bit faster.
  /// Returns the points scored.
  int recordCorrect() {
    final points = nextPoints;
    _score += points;
    _streak++;
    _bestStreak = max(_bestStreak, _streak);
    _wordsRight++;
    _wordsTried++;
    _pace = min(maxPace, _pace + paceUpPerCorrect);
    notifyListeners();
    return points;
  }

  /// Picked up a snowflake (or hit an obstacle, with a negative
  /// [amount]): the pace changes a little, staying between [minPace] and
  /// [maxPace]. Lives, streak and score aren't touched.
  void nudgePace(double amount) {
    _pace = (_pace + amount).clamp(minPace, maxPace);
    notifyListeners();
  }

  /// Fastest speed reached this run, in mph (for the results).
  double _topSpeed = 0;
  double get topSpeed => _topSpeed;

  /// Longest jump this run, in feet (0 until the first clean landing).
  int _longestJump = 0;
  int get longestJump => _longestJump;

  /// The speedometer reading now, in mph: remembered if it's the fastest.
  /// (Doesn't notify: it changes every frame.)
  void recordSpeed(double mph) {
    if (mph > _topSpeed) _topSpeed = mph;
  }

  /// A clean landing after a jump of [feet]: remembered if it's the
  /// longest.
  void recordJump(int feet) {
    if (feet <= _longestJump) return;
    _longestJump = feet;
    notifyListeners();
  }

  /// A wipeout: a life lost, streak gone, a bit slower.
  void recordWipeout() {
    _lives = max(0, _lives - 1);
    _streak = 0;
    _wordsTried++;
    _pace = max(minPace, _pace - paceDownPerWipeout);
    notifyListeners();
  }

  /// Ends the run: after crossing the finish line, or after the last life
  /// is lost.
  void endRun() {
    if (_ended) return;
    _ended = true;
    notifyListeners();
  }
}
