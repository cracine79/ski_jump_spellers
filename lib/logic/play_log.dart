import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// What the player has done over all their runs, for the badges that
/// count across runs (Trail Explorer, Homework Hero, Team Player and
/// Snow Day Streak).
class PlayHistory {
  PlayHistory({
    Set<String>? categories,
    Set<String>? finishedWith,
    this.homeworkRuns = 0,
    this.lastDay,
    this.dayStreak = 0,
    this.bestDayStreak = 0,
  }) : categories = categories ?? {},
       finishedWith = finishedWith ?? {};

  /// Categories a run has been played in (their ids).
  final Set<String> categories;

  /// Characters who've crossed the finish line (their ids).
  final Set<String> finishedWith;

  /// Runs played with a typed-in spelling list.
  int homeworkRuns;

  /// The last day played, like "2026-12-20", and how many days in a row
  /// that makes (and the most ever).
  String? lastDay;
  int dayStreak;
  int bestDayStreak;

  /// Adds a run: played in [categoryId] (null if not a category), with a
  /// typed list or not ([homework]), as [characterId], [finished] or not,
  /// on the day of [now].
  void addRun({
    required String? categoryId,
    required bool homework,
    required String characterId,
    required bool finished,
    required DateTime now,
  }) {
    if (categoryId != null) categories.add(categoryId);
    if (homework) homeworkRuns++;
    if (finished) finishedWith.add(characterId);

    final today = dayOf(now);
    if (lastDay != today) {
      final yesterday = dayOf(
        DateTime(
          now.year,
          now.month,
          now.day,
        ).subtract(const Duration(days: 1)),
      );
      dayStreak = lastDay == yesterday ? dayStreak + 1 : 1;
      lastDay = today;
    }
    if (dayStreak > bestDayStreak) bestDayStreak = dayStreak;
  }

  static String dayOf(DateTime t) =>
      '${t.year.toString().padLeft(4, '0')}-'
      '${t.month.toString().padLeft(2, '0')}-'
      '${t.day.toString().padLeft(2, '0')}';

  Map<String, dynamic> toJson() => {
    'categories': categories.toList()..sort(),
    'finishedWith': finishedWith.toList()..sort(),
    'homeworkRuns': homeworkRuns,
    'lastDay': lastDay,
    'dayStreak': dayStreak,
    'bestDayStreak': bestDayStreak,
  };

  factory PlayHistory.fromJson(Map<String, dynamic> json) => PlayHistory(
    categories: {
      for (final c in json['categories'] as List<dynamic>? ?? []) c.toString(),
    },
    finishedWith: {
      for (final c in json['finishedWith'] as List<dynamic>? ?? [])
        c.toString(),
    },
    homeworkRuns: (json['homeworkRuns'] as num?)?.toInt() ?? 0,
    lastDay: json['lastDay'] as String?,
    dayStreak: (json['dayStreak'] as num?)?.toInt() ?? 0,
    bestDayStreak: (json['bestDayStreak'] as num?)?.toInt() ?? 0,
  );
}

/// Where the [PlayHistory] is kept.
abstract interface class PlayLog {
  Future<PlayHistory> load();
  Future<void> save(PlayHistory history);
}

/// Saves on the device with shared_preferences.
class DevicePlayLog implements PlayLog {
  /// Bump the "v1" if the saved format ever changes.
  static const String key = 'play_history_v1';

  @override
  Future<PlayHistory> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(key);
    if (raw == null) return PlayHistory();
    try {
      return PlayHistory.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } on Object {
      return PlayHistory(); // Damaged data: start fresh rather than crash.
    }
  }

  @override
  Future<void> save(PlayHistory history) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(key, jsonEncode(history.toJson()));
  }
}

/// Keeps it in memory. Handy for tests.
class MemoryPlayLog implements PlayLog {
  MemoryPlayLog([PlayHistory? history]) : _history = history ?? PlayHistory();

  PlayHistory _history;

  @override
  Future<PlayHistory> load() async => PlayHistory.fromJson(_history.toJson());

  @override
  Future<void> save(PlayHistory history) async =>
      _history = PlayHistory.fromJson(history.toJson());
}
