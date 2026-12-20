import '../data/sample_words.dart';
import '../data/word_categories.dart';
import '../models/spelling_word.dart';
import 'app_settings.dart';

/// Which built-in words to play: a whole grade mixed up, or one category.
///
/// A choice is saved as text with the spelling list choice (see
/// [WordLists.activeId]): "grade:2" for 2nd grade mixed up, or
/// "category:shape_shifters" for one category. An empty choice means
/// every built-in word.
abstract final class WordChoice {
  static const String everything = '';

  static String grade(int grade) => 'grade:$grade';

  /// The player's grade mixed up (see [AppSettings.grade]), or every
  /// built-in word if the grade hasn't been asked yet.
  static String forGrade() {
    final g = AppSettings.grade.value;
    return g == 0 ? everything : grade(g);
  }

  static String category(WordCategory c) => 'category:${c.id}';

  /// Whether [id] is a choice of built-in words (not a typed-in list).
  static bool isBuiltIn(String id) =>
      id == everything || id.startsWith('grade:') || id.startsWith('category:');

  /// The grade [id] is about (a grade or a category's grade), or null.
  static int? gradeOf(String id) {
    if (id.startsWith('grade:')) return int.tryParse(id.substring(6));
    return categoryOf(id)?.grade;
  }

  /// The category [id] picks, or null.
  static WordCategory? categoryOf(String id) {
    if (!id.startsWith('category:')) return null;
    final key = id.substring(9);
    for (final c in wordCategories) {
      if (c.id == key) return c;
    }
    return null;
  }

  /// The built-in words in [category].
  static List<SpellingWord> wordsIn(WordCategory category) => [
    for (final w in sampleWords)
      if (category.patterns.contains(w.game.pattern)) w,
  ];

  /// The built-in words for [grade], every category mixed together.
  static List<SpellingWord> wordsForGrade(int grade) => [
    for (final w in sampleWords)
      if (categoryFor(w.game.pattern)?.grade == grade) w,
  ];

  /// The categories of [grade].
  static List<WordCategory> categoriesFor(int grade) => [
    for (final c in wordCategories)
      if (c.grade == grade) c,
  ];

  /// The fewest words a choice needs to be playable.
  static const int minWords = 3;

  /// The words a built-in choice plays. A choice with too few words (a
  /// grade whose words aren't written yet) plays every built-in word.
  static List<SpellingWord> words(String id) {
    final category = categoryOf(id);
    final grade = gradeOf(id);
    final picked = category != null
        ? wordsIn(category)
        : grade != null
        ? wordsForGrade(grade)
        : sampleWords;
    return picked.length >= minWords ? picked : sampleWords;
  }

  /// What a built-in choice is called: "Mix it up: 2nd grade", a
  /// category's name, or "All the words".
  static String name(String id) {
    final category = categoryOf(id);
    if (category != null) return category.name;
    final grade = gradeOf(id);
    if (grade != null) return 'Mix it up: ${ordinal(grade)} grade';
    return 'All the words';
  }

  /// "1st", "2nd", "3rd", "4th".
  static String ordinal(int n) => switch (n) {
    1 => '1st',
    2 => '2nd',
    3 => '3rd',
    _ => '${n}th',
  };
}
