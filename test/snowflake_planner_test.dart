import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:ski_jump_spellers/logic/snowflake_planner.dart';

/// The planned snowflakes, grouped into their lines, in order.
List<List<FlakeSpot>> _lines(List<FlakeSpot> spots) {
  final lines = <int, List<FlakeSpot>>{};
  for (final s in spots) {
    lines.putIfAbsent(s.line, () => []).add(s);
  }
  return lines.values.toList();
}

void main() {
  test('fair means: never ending in, or curving toward, the answer', () {
    const answerLeft = JumpZone(correctLane: 0, runwayStart: 10);
    expect(answerLeft.isFair(1, 1), isTrue); // Straight down the middle.
    expect(answerLeft.isFair(0, 0), isFalse); // Straight down the answer.
    expect(answerLeft.isFair(1, 0), isFalse); // Ends in the answer.
    expect(answerLeft.isFair(2, 1), isFalse); // Heading for the answer.
    expect(answerLeft.isFair(0, 1), isTrue); // Heading away from it.
    expect(answerLeft.isFair(1, 2), isTrue);

    const answerMiddle = JumpZone(correctLane: 1, runwayStart: 10);
    expect(answerMiddle.isFair(1, 0), isTrue); // Leaving the answer.
    expect(answerMiddle.isFair(2, 0), isTrue); // Right across, past it.
    expect(answerMiddle.isFair(0, 1), isFalse);
  });

  test('before the jumps: every line is fair, and the runway stays clear', () {
    for (var seed = 0; seed < 150; seed++) {
      final random = Random(seed);
      final zone = JumpZone(
        correctLane: seed % 3,
        runwayStart: 6,
        slack: random.nextDouble() * 0.2,
      );
      final planner = SnowflakePlanner(random: random)..restartAt(0);
      final spots = planner.planUntil(
        20,
        frequency: 1 + seed % 10,
        lineLength: 2 + seed % 9,
        zone: zone,
      );
      expect(spots, isNotEmpty, reason: 'seed $seed');
      for (final s in spots) {
        expect(s.z, lessThanOrEqualTo(zone.lastFlakeZ + 1e-9));
        expect(s.z, lessThan(zone.runwayStart));
      }
      for (final line in _lines(spots)) {
        final from = line.first.lane.round(), to = line.last.lane.round();
        expect(
          zone.isFair(from, to),
          isTrue,
          reason:
              'seed $seed: $from → $to with the answer in ${zone.correctLane}',
        );
      }
    }
  });

  test('the last line ends at a different spot before each runway', () {
    final gaps = <double>{};
    for (var seed = 0; seed < 40; seed++) {
      final random = Random(seed);
      final zone = JumpZone(
        correctLane: 2,
        runwayStart: 6,
        slack: random.nextDouble() * 0.2,
      );
      final planner = SnowflakePlanner(random: random)..restartAt(0);
      final spots = planner.planUntil(
        20,
        frequency: 5,
        lineLength: 5,
        zone: zone,
      );
      gaps.add(((zone.runwayStart - spots.last.z) * 100).roundToDouble());
    }
    // Spread out, not always the same distance.
    expect(gaps.length, greaterThan(10));
    expect(gaps.reduce(max) - gaps.reduce(min), greaterThan(15));
  });

  test('singles, straight lines and curves across lanes all appear', () {
    final planner = SnowflakePlanner(random: Random(3))..restartAt(0);
    final lines = _lines(planner.planUntil(60, frequency: 5, lineLength: 5));
    final singles = lines.where((l) => l.length == 1);
    final straight = lines.where(
      (l) => l.length > 1 && l.first.lane == l.last.lane,
    );
    final curves = lines.where((l) => l.first.lane != l.last.lane);
    expect(singles, isNotEmpty);
    expect(straight, isNotEmpty);
    expect(curves, isNotEmpty);
    for (final l in straight) {
      expect(l, hasLength(5)); // The line length setting.
    }
    // A curve glides between lanes rather than jumping.
    for (final l in curves) {
      for (var i = 1; i < l.length; i++) {
        expect((l[i].lane - l[i - 1].lane).abs(), lessThan(1.5));
      }
    }
  });

  test('frequency: 0 means none, and more means more', () {
    int count(int frequency) {
      final planner = SnowflakePlanner(random: Random(1))..restartAt(0);
      return planner.planUntil(80, frequency: frequency, lineLength: 4).length;
    }

    expect(count(0), 0);
    expect(count(10), greaterThan(count(5)));
    expect(count(5), greaterThan(count(1)));
  });

  test('planning in steps gives the same snowflakes as all at once', () {
    final allAtOnce = SnowflakePlanner(random: Random(9))..restartAt(0);
    final inSteps = SnowflakePlanner(random: Random(9))..restartAt(0);
    final a = allAtOnce.planUntil(30, frequency: 6, lineLength: 4);
    final b = [
      for (var until = 0.5; until <= 30; until += 0.5)
        ...inSteps.planUntil(until, frequency: 6, lineLength: 4),
    ];
    expect(b.map((s) => (s.lane, s.z)), a.map((s) => (s.lane, s.z)));
  });
}
