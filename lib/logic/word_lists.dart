import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../game/word_manager.dart';
import '../models/spelling_word.dart';
import '../models/word_list.dart';
import 'word_choice.dart';

/// The spelling lists grown-ups have typed in, saved on the device, and
/// which one the game plays (or the built-in words).
///
/// Call [load] once when the app starts. Each change is saved straight
/// away.
abstract final class WordLists {
  static const String _listsKey = 'word_lists_v1';
  static const String _activeKey = 'word_lists_active_v1';

  /// Every saved list, in the order they were made.
  static final ValueNotifier<List<WordList>> lists = ValueNotifier(const []);

  /// The id of the list the game plays, or a choice of built-in words
  /// (see [WordChoice]: empty for all of them).
  static final ValueNotifier<String> activeId = ValueNotifier('');

  /// Goes up whenever a list or the player's results change, so anything
  /// showing progress (the start screen) knows to look again.
  static final ValueNotifier<int> revision = ValueNotifier(0);

  /// The fewest words a list can have (one for each jump lane).
  static const int minWords = 3;

  /// The most words a list can have.
  static const int maxWords = 40;

  static Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final text = prefs.getString(_listsKey);
    var loaded = <WordList>[];
    if (text != null) {
      try {
        loaded = [
          for (final l in jsonDecode(text) as List<dynamic>)
            WordList.fromJson(l as Map<String, dynamic>),
        ];
      } on Object {
        loaded = []; // Damaged data: start fresh rather than crash.
      }
    }
    lists.value = List.unmodifiable(loaded);
    final active = prefs.getString(_activeKey) ?? '';
    // A typed list that still exists, or a built-in choice (a grade or a
    // category); anything else (a deleted list) falls back to the
    // player's grade.
    final known =
        loaded.any((l) => l.id == active) ||
        (WordChoice.isBuiltIn(active) && active.isNotEmpty);
    activeId.value = known ? active : WordChoice.forGrade();
  }

  /// The list the game plays, or null for built-in words.
  static WordList? get active {
    for (final l in lists.value) {
      if (l.id == activeId.value) return l;
    }
    return null;
  }

  /// The words the game plays.
  static List<SpellingWord> get activeWords =>
      active?.spellingWords ?? WordChoice.words(activeId.value);

  /// What's being played: the list's name, or the built-in choice's (like
  /// "Shape-Shifters" or "Mix it up: 2nd grade").
  static String get activeName =>
      active?.name ?? WordChoice.name(activeId.value);

  static WordList? byId(String id) {
    for (final l in lists.value) {
      if (l.id == id) return l;
    }
    return null;
  }

  /// A new id for a list.
  static String newId() => 'list_${DateTime.now().microsecondsSinceEpoch}';

  /// Adds [list], or replaces the saved list with the same id.
  static Future<void> save(WordList list) async {
    final all = [...lists.value];
    final i = all.indexWhere((l) => l.id == list.id);
    i >= 0 ? all[i] = list : all.add(list);
    lists.value = List.unmodifiable(all);
    await _write();
  }

  static Future<void> delete(String id) async {
    lists.value = List.unmodifiable(lists.value.where((l) => l.id != id));
    if (activeId.value == id) activeId.value = WordChoice.forGrade();
    await _write();
  }

  /// Plays the list with [id] (or a built-in choice: see [WordChoice]).
  static Future<void> setActive(String id) async {
    activeId.value = id;
    revision.value++;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_activeKey, id);
  }

  /// The player's results changed (a run was played).
  static void resultsChanged() => revision.value++;

  static Future<void> _write() async {
    revision.value++;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _listsKey,
      jsonEncode([for (final l in lists.value) l.toJson()]),
    );
    await prefs.setString(_activeKey, activeId.value);
  }
}

/// How a list is going: how many of its words are mastered, and how long
/// until the test.
class ListProgress {
  ListProgress(this.list, Map<String, WordStats> stats, {DateTime? today})
    : masteredWords = {
        for (final w in list.words)
          if (stats[w.word]?.mastered ?? false) w.word,
      },
      _today = today ?? DateTime.now();

  final WordList list;

  /// The list's words that are mastered.
  final Set<String> masteredWords;
  final DateTime _today;

  int get mastered => masteredWords.length;

  bool isMastered(String word) => masteredWords.contains(word);

  int get total => list.words.length;
  int get toGo => total - mastered;

  /// Whole days from today until the test (0 = today, negative = it has
  /// passed), or null with no test day.
  int? get daysToTest {
    final test = list.testDate;
    if (test == null) return null;
    final from = DateTime(_today.year, _today.month, _today.day);
    final to = DateTime(test.year, test.month, test.day);
    // (Rounded, as a day with a clock change isn't exactly 24 hours.)
    return (to.difference(from).inHours / 24).round();
  }

  /// "8 of 12 words mastered".
  String get masteredText => '$mastered of $total words mastered';

  /// "Test Friday", "Test today!", "Test tomorrow", "Test on Dec 24", or
  /// null with no test day (or once it has passed).
  String? get testText {
    final days = daysToTest;
    final test = list.testDate;
    if (days == null || test == null || days < 0) return null;
    if (days == 0) return 'Test today!';
    if (days == 1) return 'Test tomorrow';
    if (days < 7) return 'Test ${_weekdays[test.weekday - 1]}';
    return 'Test on ${_months[test.month - 1]} ${test.day}';
  }

  /// "3 days to go", or null with no test day (or on the day, or after).
  String? get countdownText {
    final days = daysToTest;
    if (days == null || days < 2) return null;
    return '$days days to go';
  }

  static const _weekdays = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];

  static const _months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
}
