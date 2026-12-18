/// How many stars (1 to 3) a run earns, from how many words were spelled
/// right out of those tried.
///
/// Every run earns at least 1 star, even a tough one: kids should always
/// leave with something.
class RunRating {
  /// Spell at least this share right for 2 stars, and this for 3.
  static const double twoStars = 0.6, threeStars = 0.9;

  /// Stars for [right] correct out of [tried] words.
  static int stars({required int right, required int tried}) {
    if (tried <= 0) return 1;
    final accuracy = right / tried;
    if (accuracy >= threeStars) return 3;
    if (accuracy >= twoStars) return 2;
    return 1;
  }

  /// A cheerful headline and a line under it for [stars]. Never
  /// discouraging, even when the run ended early.
  static ({String title, String message}) cheer(
    int stars, {
    required bool finished,
  }) {
    switch (stars) {
      case 3:
        return (
          title: 'SUPERSTAR!',
          message: finished
              ? 'Amazing spelling all the way down!'
              : 'Brilliant spelling!',
        );
      case 2:
        return (
          title: 'GREAT RUN!',
          message: "You're getting really good at this!",
        );
      default:
        return (
          title: 'NICE TRY!',
          message: 'Every run makes you a better speller!',
        );
    }
  }
}
