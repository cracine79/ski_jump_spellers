import 'dart:math';

// Decides where snowflakes go on the slope. No graphics here: the game asks
// for "the snowflakes up to here" and draws whatever comes back. Keeping it
// separate makes the fairness rules easy to test.

/// Where one snowflake goes.
class FlakeSpot {
  const FlakeSpot({required this.lane, required this.z, required this.line});

  /// 0 = left lane, 1 = middle, 2 = right. In between while a line curves
  /// from one lane to another (1.5 is halfway between middle and right).
  final double lane;

  /// How far down the slope (world z, in depth units).
  final double z;

  /// Which pattern it belongs to: every snowflake of one line shares it.
  final int line;
}

/// The kinds of pattern.
enum FlakePattern {
  /// One snowflake on its own.
  single,

  /// A short line down one lane.
  straight,

  /// A line that curves from one lane to another, so you have to steer
  /// along it.
  curve,
}

/// The jumps ahead, as far as the snowflakes need to know.
class JumpZone {
  const JumpZone({
    required this.correctLane,
    required this.runwayStart,
    this.slack = 0,
  });

  /// The lane of the right answer's jump.
  final int correctLane;

  /// World z where the clear runway before the jumps begins. No snowflakes
  /// from here on.
  final double runwayStart;

  /// Extra empty space before the runway, picked at random for each
  /// round, so where the last line ends gives nothing away.
  final double slack;

  /// No snowflake may be placed beyond this z.
  double get lastFlakeZ => runwayStart - slack;

  /// Whether a pattern from lane [from] to lane [to] is fair: it must not
  /// end in the right answer's lane, or curve toward it.
  ///
  /// For example, with the right jump on the left (lane 0), a line from
  /// the right to the middle (2 → 1) is not fair: it ends in the middle
  /// but is heading left, and would lead the player to the answer.
  bool isFair(int from, int to) {
    if (to == correctLane) return false;
    final heading = (to - from).sign; // -1 left, 0 straight, +1 right.
    final towardAnswer = (correctLane - to).sign;
    return heading == 0 || heading != towardAnswer;
  }
}

/// Plans the snowflakes, one pattern after another, down the slope.
class SnowflakePlanner {
  SnowflakePlanner({Random? random, this.spacing = 0.05})
    : _random = random ?? Random();

  final Random _random;

  /// The distance between snowflakes in a line (depth units).
  final double spacing;

  /// World z where the next pattern starts.
  double nextStart = 0;

  int _lineCount = 0;

  /// Starts planning again from world z [z], forgetting where the next
  /// pattern was going to go. Used after a jump, and when unseen
  /// snowflakes are cleared away for a new round.
  void restartAt(double z) => nextStart = z;

  /// Plans every pattern that starts before [untilZ].
  ///
  /// [frequency] is 0 (none) to 10 (lots). [lineLength] is the number of
  /// snowflakes in a line. While [zone] is given, every pattern is fair
  /// and nothing goes beyond its [JumpZone.lastFlakeZ].
  List<FlakeSpot> planUntil(
    double untilZ, {
    required int frequency,
    required int lineLength,
    JumpZone? zone,
  }) {
    final spots = <FlakeSpot>[];
    if (frequency <= 0) {
      nextStart = max(nextStart, untilZ); // None: skip ahead.
      return spots;
    }
    while (nextStart < untilZ) {
      final start = nextStart;
      final room = zone == null
          ? double.infinity
          : ((zone.lastFlakeZ - start) / spacing).floor() + 1;
      if (room < 1) {
        // Up against the runway: nothing more until the jump is over
        // (the game calls restartAt after landing).
        nextStart = zone!.runwayStart;
        break;
      }

      // Pick a pattern, and shorten it if it would reach the runway.
      var kind = _pickKind();
      var count = switch (kind) {
        FlakePattern.single => 1,
        FlakePattern.straight => max(2, lineLength),
        FlakePattern.curve => max(3, lineLength),
      };
      if (count > room) {
        count = room.toInt();
        if (kind == FlakePattern.curve && count < 3) {
          kind = FlakePattern.straight;
        }
        if (count == 1) kind = FlakePattern.single;
      }

      final (from, to) = _pickLanes(kind, zone);
      final line = _lineCount++;
      for (var i = 0; i < count; i++) {
        final t = count == 1 ? 0.0 : i / (count - 1);
        spots.add(
          FlakeSpot(
            lane: from + (to - from) * _smooth(t),
            z: start + i * spacing,
            line: line,
          ),
        );
      }

      // A gap before the next pattern: shorter when frequency is higher,
      // with some randomness so it doesn't feel mechanical.
      final end = start + (count - 1) * spacing;
      final gap = 1.75 / frequency * (0.6 + _random.nextDouble() * 0.8);
      nextStart = end + max(gap, spacing * 2);
    }
    return spots;
  }

  /// Singles 30%, straight lines 35%, curves 35%.
  FlakePattern _pickKind() {
    final r = _random.nextDouble();
    if (r < 0.3) return FlakePattern.single;
    if (r < 0.65) return FlakePattern.straight;
    return FlakePattern.curve;
  }

  /// The lanes a pattern starts and ends in: fair ones only when [zone]
  /// is given. Curves to the next lane are more common than curves right
  /// across the run.
  (int, int) _pickLanes(FlakePattern kind, JumpZone? zone) {
    final choices = <(int, int)>[];
    for (var from = 0; from < 3; from++) {
      for (var to = 0; to < 3; to++) {
        final curves = from != to;
        if (curves != (kind == FlakePattern.curve)) continue;
        if (zone != null && !zone.isFair(from, to)) continue;
        // Next-lane curves go in three times, so they're picked more.
        final weight = (to - from).abs() == 2 ? 1 : 3;
        for (var w = 0; w < weight; w++) {
          choices.add((from, to));
        }
      }
    }
    // There are always fair straight lines (two lanes aren't the answer),
    // and fair curves (toward the side away from the answer).
    return choices[_random.nextInt(choices.length)];
  }

  static double _smooth(double t) => t * t * (3 - 2 * t);
}
