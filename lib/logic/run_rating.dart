import '../game/game_settings.dart';
import 'run_stats.dart';

/// How many stars (0 to 3) a run earns.
///
///  - Run out of lives before the finish: 0 stars.
///  - Finish the course: 1 star, or more for a high rating:
///    2 stars at [twoStars] or better, 3 at [threeStars] or better (and
///    only on a course of at least [threeStarMinWords] words).
///
/// The rating (0 to 1) mixes points and snowflakes, so wrong answers
/// (fewer points, streak lost, no jump bonus) and crashes (snowflakes
/// lost) both matter: [pointsWeight] of it is the points scored out of
/// the most possible, and the rest is the share of the slope's
/// snowflakes picked up and kept.
class RunRating {
  static const double pointsWeight = GameSettings.starPointsWeight;
  static const double twoStars = GameSettings.twoStarRating;
  static const double threeStars = GameSettings.threeStarRating;
  static const int threeStarMinWords = GameSettings.threeStarMinWords;

  /// Points scored out of the most possible (0 to 1).
  static double pointsShare(RunStats s) =>
      s.perfectScore <= 0 ? 0 : (s.score / s.perfectScore).clamp(0.0, 1.0);

  /// Snowflakes from the slope kept, out of all that reached the skier
  /// (0 to 1): missing them or losing them in a crash lowers it. (Jump
  /// bonuses aren't counted here: right answers already score points.)
  static double snowflakeShare(RunStats s) {
    if (s.snowflakesOffered <= 0) return 1;
    final kept = s.snowflakesEarned - s.bonusSnowflakes;
    return (kept / s.snowflakesOffered).clamp(0.0, 1.0);
  }

  /// The run's rating, 0 to 1.
  static double rating(RunStats s) =>
      pointsWeight * pointsShare(s) + (1 - pointsWeight) * snowflakeShare(s);

  /// Stars for the run [s].
  static int starsFor(RunStats s) => stars(
    finished: s.finishedCourse,
    courseLength: s.courseLength,
    rating: rating(s),
  );

  /// Stars for a run that [finished] (or not), with [courseLength] words
  /// and the given [rating].
  static int stars({
    required bool finished,
    required int courseLength,
    required double rating,
  }) {
    if (!finished) return 0;
    if (rating >= threeStars && courseLength >= threeStarMinWords) return 3;
    if (rating >= twoStars) return 2;
    return 1;
  }

  /// A cheerful headline and a line under it for [stars]. Never
  /// discouraging, even when the run ended early.
  static ({String title, String message}) cheer(
    int stars, {
    required bool finished,
    int courseLength = threeStarMinWords,
  }) {
    if (!finished) {
      return (
        title: 'SO CLOSE!',
        message: 'Reach the finish line to earn stars!',
      );
    }
    switch (stars) {
      case 3:
        return (
          title: 'SUPERSTAR!',
          message: 'Amazing spelling all the way down!',
        );
      case 2:
        return (
          title: 'GREAT RUN!',
          message: courseLength < threeStarMinWords
              ? 'Try a course of $threeStarMinWords words or more for 3 stars!'
              : "You're getting really good at this!",
        );
      default:
        return (
          title: 'YOU MADE IT!',
          message: 'Grab more snowflakes and spell them right for more stars!',
        );
    }
  }
}
