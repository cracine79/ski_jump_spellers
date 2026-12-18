import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:ski_jump_spellers/logic/obstacle_planner.dart';
import 'package:ski_jump_spellers/logic/run_stats.dart';

/// The planned obstacles grouped into rows (same z), in order.
List<List<ObstacleSpot>> _rows(List<ObstacleSpot> spots) {
  final rows = <double, List<ObstacleSpot>>{};
  for (final s in spots) {
    rows.putIfAbsent(s.z, () => []).add(s);
  }
  return rows.values.toList();
}

void main() {
  test('always a clear lane, and room to steer between rows', () {
    for (var seed = 0; seed < 60; seed++) {
      final planner = ObstaclePlanner(random: Random(seed))..restartAt(0);
      final spots = planner.planUntil(40, density: 1.0 + seed % 15);
      final rows = _rows(spots);
      expect(rows, isNotEmpty);
      for (final row in rows) {
        expect(row.length, lessThanOrEqualTo(2), reason: 'seed $seed');
        expect(row.map((s) => s.lane).toSet().length, row.length);
      }
      for (var i = 1; i < rows.length; i++) {
        expect(
          rows[i].first.z - rows[i - 1].first.z,
          greaterThanOrEqualTo(ObstaclePlanner.minRowGap - 1e-9),
        );
      }
    }
  });

  test('nothing in the runway, nothing where a snowflake is', () {
    for (var seed = 0; seed < 40; seed++) {
      final planner = ObstaclePlanner(random: Random(seed))..restartAt(0);
      final spots = planner.planUntil(
        30,
        density: 8,
        blockFrom: 12,
        // Pretend the middle lane is full of snowflakes.
        laneTaken: (lane, z) => lane == 1,
      );
      for (final s in spots) {
        expect(s.z, lessThan(12));
        expect(s.lane, isNot(1));
      }
    }
  });

  test('density: 0 means none, more means more', () {
    int count(double density) {
      final planner = ObstaclePlanner(random: Random(2))..restartAt(0);
      return planner.planUntil(100, density: density).length;
    }

    expect(count(0), 0);
    expect(count(8), greaterThan(count(4)));
    expect(count(4), greaterThan(count(1)));
  });

  test('every kind of obstacle turns up', () {
    final planner = ObstaclePlanner(random: Random(5))..restartAt(0);
    final kinds = planner.planUntil(200, density: 5).map((s) => s.kind);
    expect(kinds.toSet(), ObstacleKind.values.toSet());
  });

  test('snowflakes lost: 20%, at least 5, at most 25, never below zero', () {
    expect(RunStats.snowflakeLoss(0), 0);
    expect(RunStats.snowflakeLoss(3), 3); // Can't lose more than you have.
    expect(RunStats.snowflakeLoss(10), 5); // At least 5.
    expect(RunStats.snowflakeLoss(60), 12); // 20%.
    expect(RunStats.snowflakeLoss(500), 25); // At most 25.
    expect(RunStats.snowflakeLoss(60, percent: 0), 0); // Turned off.

    final stats = RunStats()..earnSnowflakes(8);
    stats
      ..snowflakesArrived(8)
      ..loseSnowflakes(RunStats.snowflakeLoss(stats.snowflakesEarned));
    expect(stats.snowflakesEarned, 3);
    expect(stats.snowflakes, 3);
  });

  test('busy rows never leave the only gap two lanes away', () {
    for (var seed = 0; seed < 80; seed++) {
      final planner = ObstaclePlanner(random: Random(seed))..restartAt(0);
      final rows = _rows(planner.planUntil(60, density: 10));
      var lastOpen = {0, 1, 2};
      var lastZ = -100.0;
      for (final row in rows) {
        final open = {0, 1, 2}..removeAll(row.map((s) => s.lane));
        if (row.first.z - lastZ < ObstaclePlanner.reachGap) {
          expect(
            open.any((o) => lastOpen.any((l) => (o - l).abs() <= 1)),
            isTrue,
            reason: 'seed $seed at z ${row.first.z}',
          );
        }
        lastOpen = open;
        lastZ = row.first.z;
      }
    }
  });

  test('the end of a course is much busier than the start', () {
    int count(double density) {
      var total = 0;
      for (var seed = 0; seed < 20; seed++) {
        final planner = ObstaclePlanner(random: Random(seed))..restartAt(0);
        total += planner.planUntil(30, density: density).length;
      }
      return total;
    }

    // The defaults: density 4, times 0.4 at the start and 2.8 at the end.
    final start = count(4 * 0.4), end = count(4 * 2.8);
    expect(end, greaterThan(start * 4));
  });
}
