/// One word the player can be asked to spell.
///
/// The top-level fields describe the word itself (used for the "hear it",
/// "what does it mean?" and "use it in a sentence" features). The [game]
/// field holds everything the ski-jump round needs: which letters are hidden
/// and which choices to show.
class SpellingWord {
  const SpellingWord({
    required this.word,
    required this.definition,
    required this.phonetic,
    required this.sentence,
    required this.game,
  });

  /// The correctly spelled word, e.g. "knife".
  final String word;

  /// A short, kid-friendly meaning.
  final String definition;

  /// How the word sounds, written in IPA, e.g. "/naɪf/".
  final String phonetic;

  /// An example sentence that uses the word.
  final String sentence;

  /// The puzzle for this word.
  final WordGame game;

  /// Builds a SpellingWord from a decoded JSON map,
  /// e.g. one loaded from a file or a server.
  factory SpellingWord.fromJson(Map<String, dynamic> json) {
    return SpellingWord(
      word: json['word'] as String,
      definition: json['definition'] as String,
      phonetic: json['phonetic'] as String,
      sentence: json['sentence'] as String,
      game: WordGame.fromJson(json['game'] as Map<String, dynamic>),
    );
  }

  /// Turns this word back into a JSON-ready map.
  Map<String, dynamic> toJson() => {
    'word': word,
    'definition': definition,
    'phonetic': phonetic,
    'sentence': sentence,
    'game': game.toJson(),
  };
}

/// The fill-in-the-gap puzzle for one word.
///
/// Example for "write":
///   display: "_ite"         (one "_" marks the gap, whatever its length)
///   missing: "wr"           (the correct answer)
///   options: ["wr", "r", "whr"]  (exactly 3: the answer plus 2 mistakes)
///
/// The sign shows the gap as one blank of the same width every time, so
/// the player can't tell how many letters are missing.
class WordGame {
  const WordGame({
    required this.display,
    required this.missing,
    required this.options,
    required this.pattern,
    required this.difficulty,
  });

  /// The word with a single "_" where the missing letters go.
  final String display;

  /// The letters the player has to choose. This is the correct answer.
  final String missing;

  /// All choices shown to the player: the answer plus two wrong ones.
  final List<String> options;

  /// The spelling pattern being practiced, e.g. "silent_letter".
  final String pattern;

  /// 1 = easy, 2 = medium, 3 = hard.
  final int difficulty;

  /// How many options every word should have: one jump per lane.
  static const int optionCount = 3;

  /// Where the gap is in [display] (and where [missing] starts in the word).
  int get gapIndex => display.indexOf('_');

  /// The letters before and after the gap, e.g. "" and "ite" for "_ite".
  String get before => display.substring(0, gapIndex);
  String get after => display.substring(gapIndex + 1);

  /// The word with [letters] in the gap, e.g. "rite" for "r".
  String filledWith(String letters) => '$before$letters$after';

  /// True if [choice] is the right answer.
  bool isCorrect(String choice) => choice == missing;

  /// Anything wrong with this puzzle for [word] (empty when it's fine).
  /// Used by the tests, and handy for checking new words.
  List<String> problems(String word) => [
    if ('_'.allMatches(display).length != 1) '"$display" needs exactly one "_"',
    if ('_'.allMatches(display).length == 1 && filledWith(missing) != word)
      '"$display" with "$missing" does not spell "$word"',
    if (!options.contains(missing)) 'options must include "$missing"',
    if (options.toSet().length != optionCount)
      'needs exactly $optionCount different options',
    if (missing.contains('wh') && !options.contains('w'))
      'answers with "wh" need "w" as a wrong option',
    if (difficulty < 1 || difficulty > 3) 'difficulty must be 1, 2 or 3',
  ];

  /// Reads a puzzle from JSON. An old-style "start" field is ignored: the
  /// "_" in [display] says where the gap is.
  factory WordGame.fromJson(Map<String, dynamic> json) {
    return WordGame(
      display: json['display'] as String,
      missing: json['missing'] as String,
      options: List<String>.from(json['options'] as List),
      pattern: json['pattern'] as String,
      difficulty: json['difficulty'] as int,
    );
  }

  Map<String, dynamic> toJson() => {
    'display': display,
    'missing': missing,
    'options': options,
    'pattern': pattern,
    'difficulty': difficulty,
  };
}
