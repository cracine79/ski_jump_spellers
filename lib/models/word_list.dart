import 'spelling_word.dart';

/// A spelling list a grown-up typed in, like this week's words from
/// school: a name, an optional test day, and the words.
class WordList {
  const WordList({
    required this.id,
    required this.name,
    required this.words,
    this.testDate,
  });

  /// Never changes, even if the list is renamed.
  final String id;

  /// Like "Week 12".
  final String name;

  /// The day of the spelling test (the time of day is ignored), or null.
  final DateTime? testDate;

  final List<ListWord> words;

  /// The words as the game plays them.
  List<SpellingWord> get spellingWords => [for (final w in words) w.toWord()];

  WordList copyWith({
    String? name,
    DateTime? testDate,
    bool clearTestDate = false,
    List<ListWord>? words,
  }) => WordList(
    id: id,
    name: name ?? this.name,
    testDate: clearTestDate ? null : testDate ?? this.testDate,
    words: words ?? this.words,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'testDate': testDate?.toIso8601String(),
    'words': [for (final w in words) w.toJson()],
  };

  factory WordList.fromJson(Map<String, dynamic> json) => WordList(
    id: json['id'] as String,
    name: json['name'] as String,
    testDate: DateTime.tryParse(json['testDate'] as String? ?? ''),
    words: [
      for (final w in json['words'] as List<dynamic>)
        ListWord.fromJson(w as Map<String, dynamic>),
    ],
  );
}

/// One word on a [WordList]: the word, its puzzle, and an optional
/// sentence for the voice to read.
class ListWord {
  const ListWord({required this.word, required this.game, this.sentence = ''});

  final String word;
  final WordGame game;

  /// Empty if the grown-up didn't type one: the voice then says the word
  /// on its own instead.
  final String sentence;

  SpellingWord toWord() => SpellingWord(
    word: word,
    definition: '',
    phonetic: '',
    sentence: sentence,
    game: game,
  );

  Map<String, dynamic> toJson() => {
    'word': word,
    'sentence': sentence,
    'game': game.toJson(),
  };

  factory ListWord.fromJson(Map<String, dynamic> json) => ListWord(
    word: json['word'] as String,
    sentence: json['sentence'] as String? ?? '',
    game: WordGame.fromJson(json['game'] as Map<String, dynamic>),
  );
}
