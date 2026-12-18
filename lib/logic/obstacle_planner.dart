import 'dart:math';

// Decides where obstacles go on the slope. No graphics here (like the
// snowflake planner), so the rules are easy to test:
//  - obstacles come in rows across the run, one or two in a row, never
//    three: there's always a clear lane;
//  - rows are far enough apart to steer between them;
//  - nothing goes past a "blocked" point (the runway before the jumps);
//  - nothing goes where a snowflake already is.

/// The kinds of obstacle, with their picture names on the sheet.
enum ObstacleKind {
  rock('rock', hit: 'rock_hit'),
  snowman('snowman', hit: 'snowman_body'),
  log('log'),
  ice('ice'),
  stump('stump'),
  slowSign('slow_sign', hit: 'slow_sign_hit');

  const ObstacleKind(this.frame, {this.hit});

  /// The picture before it's hit.
  final String frame;

  /// The picture after it's hit (null: it stays the same).
  final String? hit;
}

/// Where one obstacle goes.
class ObstacleSpot {
  const ObstacleSpot({required this.lane, required this.z, required this.kind});

  /// 0 = left lane, 1 = middle, 2 = right.
  final int lane;

  /// How far down the slope (world z, in depth units).
  final double z;

  final ObstacleKind kind;
}

/// Plans the obstacles, one row after another, down the slope.
class ObstaclePlanner {
  ObstaclePlanner({Random? random}) : _random = random ?? Random();

  final Random _random;

  /// Rows are never closer than this (depth units): about a second at
  /// normal speed, plenty of time to change lanes.
  static const double minRowGap = 0.4;

  /// World z of the next row.
  double nextRowZ = 0;

  /// Starts planning again from world z [z].
  void restartAt(double z) {
    nextRowZ = z;
    _lastOpen = {0, 1, 2};
  }

  /// The lanes left open in the last row, and where that row was.
  Set<int> _lastOpen = {0, 1, 2};
  double _lastRowZ = -100;

  /// Rows closer than this to the last one must keep an open lane next to
  /// (or the same as) one of the last row's open lanes.
  static const double reachGap = 0.9;

  /// Whether blocking [blocked] at [z] leaves an open lane the skier can
  /// reach from the last row's open lanes in time.
  bool _reachable(List<int> blocked, double z) {
    if (z - _lastRowZ >= reachGap) return true;
    final open = {0, 1, 2}..removeAll(blocked);
    return open.any((o) => _lastOpen.any((l) => (o - l).abs() <= 1));
  }

  /// Plans every row before [untilZ].
  ///
  /// [density] says how often rows come: 0 means none, 10 means lots.
  /// Rows are at least [minGap] apart (more when the slope is fast).
  /// Nothing is placed at or past [blockFrom]. [laneTaken] says whether
  /// something else (a snowflake) is already in a lane near a z.
  List<ObstacleSpot> planUntil(
    double untilZ, {
    required double density,
    double? blockFrom,
    double minGap = minRowGap,
    bool Function(int lane, double z)? laneTaken,
  }) {
    final spots = <ObstacleSpot>[];
    if (density <= 0) {
      nextRowZ = max(nextRowZ, untilZ);
      return spots;
    }
    while (nextRowZ < untilZ) {
      final z = nextRowZ;
      if (blockFrom != null && z >= blockFrom) {
        // Up against the runway: wait until the game says to go on.
        nextRowZ = blockFrom;
        break;
      }

      // One obstacle, or two when it's busy (more often the busier it
      // gets). Never three, so there's always a way through.
      final twoChance = density < 4
          ? 0.0
          : min(0.55, 0.3 + (density - 4) * 0.05);
      final count = _random.nextDouble() < twoChance ? 2 : 1;
      final lanes = [0, 1, 2]..shuffle(_random);
      final free = [
        for (final lane in lanes)
          if (laneTaken == null || !laneTaken(lane, z)) lane,
      ];
      var blocked = free.take(count).toList();
      if (blocked.length == 2 && !_reachable(blocked, z)) {
        // The one open lane would be two lanes away from the last open
        // lane, too far to steer in time: block just one lane instead.
        blocked = blocked.take(1).toList();
      }
      for (final lane in blocked) {
        spots.add(ObstacleSpot(lane: lane, z: z, kind: _pickKind()));
      }
      _lastOpen = {0, 1, 2}..removeAll(blocked);
      _lastRowZ = z;

      // The gap to the next row: shorter when busier, a little random.
      final gap = 3.2 / density * (0.7 + _random.nextDouble() * 0.6);
      nextRowZ = z + max(gap, minGap);
    }
    return spots;
  }

  /// Rocks and stumps a bit more often than the rest.
  ObstacleKind _pickKind() {
    const weights = {
      ObstacleKind.rock: 22,
      ObstacleKind.snowman: 15,
      ObstacleKind.log: 15,
      ObstacleKind.ice: 15,
      ObstacleKind.stump: 18,
      ObstacleKind.slowSign: 15,
    };
    var pick = _random.nextInt(weights.values.reduce((a, b) => a + b));
    for (final MapEntry(:key, :value) in weights.entries) {
      if (pick < value) return key;
      pick -= value;
    }
    return ObstacleKind.rock;
  }
}
