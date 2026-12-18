import 'package:flutter/foundation.dart';

import 'game_settings.dart';

/// Values you can change while the app is running, from the debug panel
/// (the bug button on the start screen, only in debug builds).
///
/// Each one starts at its default from [GameSettings]. Changes last until
/// the app is closed; they aren't saved. To change a default for good,
/// edit [GameSettings].
///
/// They're [ValueNotifier]s: a box holding one value that tells anyone
/// listening when it changes, so the debug panel redraws itself.
abstract final class DebugTweaks {
  /// Words in each course. Read when a new run starts.
  static final ValueNotifier<int> wordsPerCourse = ValueNotifier(
    GameSettings.wordsPerCourse,
  );

  /// How long the word stays after a right answer, in tenths of a second.
  static final ValueNotifier<int> wordHoldCorrectTenths = ValueNotifier(
    (GameSettings.wordHoldAfterCorrect * 10).round(),
  );

  /// How long the corrected word stays after a wrong answer, in tenths.
  static final ValueNotifier<int> wordHoldWrongTenths = ValueNotifier(
    (GameSettings.wordHoldAfterWrong * 10).round(),
  );

  /// Camera pan at the top of a jump, in % of the screen: 0 to 30.
  static final ValueNotifier<int> cameraPanPercent = ValueNotifier(
    GameSettings.cameraPanPercent,
  );

  /// When the landings start being revealed, in % of the air time.
  static final ValueNotifier<int> landingRevealStart = ValueNotifier(
    GameSettings.landingRevealStart,
  );

  /// How long the reveal takes, in % of the air time.
  static final ValueNotifier<int> landingRevealLength = ValueNotifier(
    GameSettings.landingRevealLength,
  );

  /// The smallest and largest course the debug panel allows.
  static const int minWords = 1, maxWords = 50;

  /// How often snowflakes appear: 0 (never) to 10. Used straight away.
  static final ValueNotifier<int> snowflakeFrequency = ValueNotifier(
    GameSettings.snowflakeFrequency,
  );

  /// Snowflakes in a line: 2 to 10. Used straight away.
  static final ValueNotifier<int> snowflakeLineLength = ValueNotifier(
    GameSettings.snowflakeLineLength,
  );

  /// Pickup radius, as a % of a lane's width: 20 to 100. Used straight
  /// away.
  static final ValueNotifier<int> snowflakePickupRadius = ValueNotifier(
    GameSettings.snowflakePickupRadius,
  );

  /// How many obstacles: 0 (none) to 10.
  static final ValueNotifier<int> obstacleDensity = ValueNotifier(
    GameSettings.obstacleDensity,
  );

  /// How busy obstacles get by the finish, in tenths of
  /// [obstacleDensity]: 10 to 40 (22 means 2.2 times as busy).
  static final ValueNotifier<int> obstacleEndTenths = ValueNotifier(
    (GameSettings.obstacleEndShare * 10).round(),
  );

  /// Closest rows by the finish, in hundredths of a depth unit: 10 to 40.
  static final ValueNotifier<int> obstacleEndGapHundredths = ValueNotifier(
    (GameSettings.obstacleEndGap * 100).round(),
  );

  /// Extra speed by the finish line, in %: 0 to 80.
  static final ValueNotifier<int> endSpeedUp = ValueNotifier(
    GameSettings.endSpeedUp,
  );

  /// Speed limit at the start of a course, in tenths (12 = 1.2×): 10 to 20.
  static final ValueNotifier<int> speedLimitStartTenths = ValueNotifier(
    (GameSettings.speedLimitAtStart * 10).round(),
  );

  /// Top speed by the finish, in tenths (25 = 2.5×): 15 to 35.
  static final ValueNotifier<int> topSpeedTenths = ValueNotifier(
    (GameSettings.topSpeed * 10).round(),
  );

  /// Pace added per snowflake, in thousandths (5 = 0.005): 0 to 20.
  static final ValueNotifier<int> snowflakeSpeedUpThousandths = ValueNotifier(
    (GameSettings.paceUpPerSnowflake * 1000).round(),
  );

  /// Pace lost per obstacle hit, in hundredths (5 = 0.05): 0 to 20.
  static final ValueNotifier<int> hitSpeedLossHundredths = ValueNotifier(
    (GameSettings.paceDownPerHit * 100).round(),
  );

  /// Obstacle hitbox, as a % of its drawn width: 40 to 100.
  static final ValueNotifier<int> obstacleHitbox = ValueNotifier(
    GameSettings.obstacleHitbox,
  );

  /// How much slower after a hit, in %: 0 to 80.
  static final ValueNotifier<int> obstacleSlowdown = ValueNotifier(
    GameSettings.obstacleSlowdown,
  );

  /// Share of the run's snowflakes lost in a hit, in %: 0 to 50.
  static final ValueNotifier<int> snowflakeLossPercent = ValueNotifier(
    GameSettings.snowflakeLossPercent,
  );

  /// Can't be hit again for this long, in tenths of a second: 0 to 30.
  static final ValueNotifier<int> invincibleTenths = ValueNotifier(
    GameSettings.invincibleTenths,
  );

  /// Puts every value back to its default.
  static void reset() {
    wordsPerCourse.value = GameSettings.wordsPerCourse;
    cameraPanPercent.value = GameSettings.cameraPanPercent;
    landingRevealStart.value = GameSettings.landingRevealStart;
    landingRevealLength.value = GameSettings.landingRevealLength;
    wordHoldCorrectTenths.value = (GameSettings.wordHoldAfterCorrect * 10)
        .round();
    wordHoldWrongTenths.value = (GameSettings.wordHoldAfterWrong * 10).round();
    snowflakeFrequency.value = GameSettings.snowflakeFrequency;
    snowflakeLineLength.value = GameSettings.snowflakeLineLength;
    snowflakePickupRadius.value = GameSettings.snowflakePickupRadius;
    obstacleDensity.value = GameSettings.obstacleDensity;
    obstacleHitbox.value = GameSettings.obstacleHitbox;
    obstacleEndTenths.value = (GameSettings.obstacleEndShare * 10).round();
    endSpeedUp.value = GameSettings.endSpeedUp;
    speedLimitStartTenths.value = (GameSettings.speedLimitAtStart * 10).round();
    topSpeedTenths.value = (GameSettings.topSpeed * 10).round();
    snowflakeSpeedUpThousandths.value = (GameSettings.paceUpPerSnowflake * 1000)
        .round();
    hitSpeedLossHundredths.value = (GameSettings.paceDownPerHit * 100).round();
    obstacleEndGapHundredths.value = (GameSettings.obstacleEndGap * 100)
        .round();
    obstacleSlowdown.value = GameSettings.obstacleSlowdown;
    snowflakeLossPercent.value = GameSettings.snowflakeLossPercent;
    invincibleTenths.value = GameSettings.invincibleTenths;
  }
}
