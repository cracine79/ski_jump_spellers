import 'package:flutter_test/flutter_test.dart';
import 'package:ski_jump_spellers/logic/run_stats.dart';

void main() {
  test('right answers score points with a growing streak bonus', () {
    final stats = RunStats(
      pointsPerWord: 100,
      streakBonusStep: 50,
      maxStreakBonus: 120,
    );
    expect(stats.recordCorrect(), 100); // 1st in a row: no bonus.
    expect(stats.recordCorrect(), 150);
    expect(stats.recordCorrect(), 200);
    expect(stats.recordCorrect(), 220); // Bonus capped at 120.
    expect(stats.score, 670);
    expect(stats.streak, 4);
    expect(stats.wordsRight, 4);
  });

  test('a wipeout loses a life and the streak, keeps the best streak', () {
    final stats = RunStats(startingLives: 3);
    stats
      ..recordCorrect()
      ..recordCorrect()
      ..recordWipeout();
    expect(stats.lives, 2);
    expect(stats.streak, 0);
    expect(stats.bestStreak, 2);
    expect(stats.recordCorrect(), stats.pointsPerWord); // Bonus starts over.
  });

  test('out of lives after the last one; ending is separate', () {
    final stats = RunStats(startingLives: 2);
    stats.recordWipeout();
    expect(stats.outOfLives, isFalse);
    stats.recordWipeout();
    expect(stats.outOfLives, isTrue);
    expect(stats.ended, isFalse); // The game ends it after the wipeout.
    stats.endRun();
    expect(stats.ended, isTrue);
    stats.recordWipeout();
    expect(stats.lives, 0); // Never below zero.
  });

  test('pace speeds up with right answers, eases off, stays in range', () {
    final stats = RunStats(
      startPace: 1,
      minPace: 0.8,
      maxPace: 1.2,
      paceUpPerCorrect: 0.1,
      paceDownPerWipeout: 0.25,
    );
    stats.recordCorrect();
    expect(stats.pace, closeTo(1.1, 1e-9));
    for (var i = 0; i < 10; i++) {
      stats.recordCorrect();
    }
    expect(stats.pace, 1.2);
    stats.recordWipeout();
    expect(stats.pace, closeTo(0.95, 1e-9));
    stats
      ..recordWipeout()
      ..recordWipeout();
    expect(stats.pace, 0.8);
  });

  test('super tricks from 5 in a row, until a wipeout', () {
    final stats = RunStats(superTrickStreak: 5);
    final supers = <bool>[];
    for (var i = 0; i < 7; i++) {
      supers.add(stats.nextIsSuperTrick);
      stats.recordCorrect();
    }
    expect(supers, [false, false, false, false, true, true, true]);
    stats.recordWipeout();
    expect(stats.nextIsSuperTrick, isFalse); // Back to the start.
  });

  test('progress counts every answer until the course is complete', () {
    final stats = RunStats(courseLength: 4, startingLives: 3);
    expect(stats.progress, 0);
    stats
      ..recordCorrect()
      ..recordWipeout();
    expect(stats.progress, 0.5); // Right or wrong, each word counts.
    expect(stats.courseComplete, isFalse);
    stats
      ..recordCorrect()
      ..recordCorrect();
    expect(stats.progress, 1);
    expect(stats.courseComplete, isTrue);
    stats.endRun();
    expect(stats.finishedCourse, isTrue);
  });

  test('running out of lives is not finishing the course', () {
    final stats = RunStats(courseLength: 10, startingLives: 1)
      ..recordWipeout()
      ..endRun();
    expect(stats.ended, isTrue);
    expect(stats.finishedCourse, isFalse);
    expect(stats.courseComplete, isFalse);
  });

  test('slope snowflakes kept are worth 2 points each; bonuses are not', () {
    final stats = RunStats()
      ..earnSnowflakes(10) // Picked up on the slope.
      ..earnSnowflakes(6, jumpBonus: true) // For a right answer.
      ..recordCorrect();
    expect(stats.slopeSnowflakesKept, 10);
    expect(stats.snowflakePoints, 20);
    expect(stats.totalScore, stats.score + 20);

    // A crash knocks some loose: they come off the score too.
    stats.loseSnowflakes(4);
    expect(stats.slopeSnowflakesKept, 6);
    expect(stats.totalScore, stats.score + 12);
  });

  test(
    'a perfect run, and the bonus word adds to the score, not the stars',
    () {
      final stats = RunStats(courseLength: 2, bonusWordPoints: 300);
      stats.recordCorrect();
      expect(stats.perfectRun, isFalse); // Not finished yet.
      stats.recordCorrect();
      expect(stats.perfectRun, isTrue);
      final score = stats.score, total = stats.totalScore;
      expect(stats.bonusWordRight, isNull);
      stats.recordBonusWord(correct: true);
      expect(stats.bonusWordRight, isTrue);
      expect(stats.score, score);
      expect(stats.totalScore, total + 300);
      expect(stats.wordsTried, 2);
      expect(stats.streak, 2);

      final missed = RunStats(courseLength: 1, startingLives: 3)
        ..recordCorrect()
        ..recordBonusWord(correct: false);
      expect(missed.bonusPoints, 0);
      expect(missed.lives, 3);

      final mistake = RunStats(courseLength: 2)
        ..recordWipeout()
        ..recordCorrect();
      expect(mistake.courseComplete, isTrue);
      expect(mistake.perfectRun, isFalse);
    },
  );
}
