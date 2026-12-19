import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Which shelf a badge sits on in the Trophies screen.
enum BadgeGroup {
  skiing('Skiing'),
  spelling('Spelling'),
  collecting('Collecting');

  const BadgeGroup(this.title);
  final String title;
}

/// Everything a badge can be judged on: this run, plus the lifetime
/// totals once the run has been saved.
class BadgeFacts {
  const BadgeFacts({
    this.finished = false,
    this.courseLength = 0,
    this.wordsRight = 0,
    this.obstaclesHit = 0,
    this.snowflakesOffered = 0,
    this.snowflakesMissed = 0,
    this.longestJump = 0,
    this.topSpeed = 0,
    this.bestStreak = 0,
    this.comebacks = 0,
    this.wordsMastered = 0,
    this.listReadyForTest = false,
    this.runsPlayed = 0,
    this.charactersUnlocked = false,
    this.snowflakesTotal = 0,
  });

  /// Crossed the finish line (didn't run out of lives).
  final bool finished;
  final int courseLength;
  final int wordsRight;
  final int obstaclesHit;

  /// Snowflakes on the slope that reached the skier this run, and how
  /// many of those weren't picked up.
  final int snowflakesOffered;
  final int snowflakesMissed;

  /// Longest clean jump this run, in feet.
  final int longestJump;

  /// Fastest this run, in mph.
  final double topSpeed;
  final int bestStreak;

  /// Words got right after being missed earlier the same run.
  final int comebacks;

  /// Words mastered, in all lists and the built-in words.
  final int wordsMastered;

  /// Every word in the spelling list being played is mastered, on or
  /// before its test day.
  final bool listReadyForTest;

  /// Runs played, this one included.
  final int runsPlayed;

  /// Every character unlocked.
  final bool charactersUnlocked;
  final int snowflakesTotal;
}

/// A badge. Most come in bronze, silver and gold ([goals] has three
/// numbers); some are just earned or not (one goal).
class GameBadge {
  const GameBadge({
    required this.id,
    required this.name,
    required this.group,
    required this.icon,
    required this.color,
    required this.goals,
    required this.measure,
    required this.hint,
  });

  /// Saved on the device: never change one once it's out.
  final String id;
  final String name;
  final BadgeGroup group;
  final IconData icon;

  /// The colour of its icon.
  final Color color;

  /// What [measure] must reach for each level, lowest first.
  final List<num> goals;

  /// The number this badge is judged on.
  final num Function(BadgeFacts facts) measure;

  /// What to do to reach [goal], like "Jump 80 ft".
  final String Function(num goal) hint;

  /// How many levels it has: 3 for bronze, silver and gold, or 1.
  int get levels => goals.length;

  bool get tiered => levels > 1;

  /// The level [facts] reach: 0 (none) up to [levels].
  int levelFor(BadgeFacts facts) {
    final value = measure(facts);
    var level = 0;
    for (final goal in goals) {
      if (value >= goal) level++;
    }
    return level;
  }

  /// What to do for the level after [level] (null once it's maxed).
  String? nextHint(int level) => level >= levels ? null : hint(goals[level]);

  /// The name with its level, like "Big Air (Silver)".
  String nameAt(int level) =>
      tiered && level > 0 ? '$name (${tierName(level)})' : name;

  static String tierName(int level) => switch (level) {
    1 => 'Bronze',
    2 => 'Silver',
    _ => 'Gold',
  };
}

/// Bronze, silver and gold, for the ring round a badge.
abstract final class TierColors {
  static const bronze = Color(0xFFD9853B);
  static const silver = Color(0xFF9FB4D4);
  static const gold = Color(0xFFFFC928);
  static const locked = Color(0xFFD3D7E4);

  /// The ring colour for [level] of a badge with [levels] levels. A
  /// one-level badge is gold once earned.
  static Color forLevel(int level, int levels) {
    if (level <= 0) return locked;
    if (levels == 1) return gold;
    return switch (level) {
      1 => bronze,
      2 => silver,
      _ => gold,
    };
  }
}

num _done(bool yes) => yes ? 1 : 0;

/// Every badge, in the order they're shown.
///
/// The jump and speed goals come from how the game plays: early jumps go
/// about 40 ft at about 27 mph, and a near-perfect run ends with jumps
/// over 110 ft at about 60 mph.
final List<GameBadge> allBadges = [
  // ── Skiing ──
  GameBadge(
    id: 'clean_run',
    name: 'Clean Run',
    group: BadgeGroup.skiing,
    icon: Icons.shield_rounded,
    color: Color(0xFF34B54A),
    goals: const [1],
    measure: (f) => _done(f.finished && f.obstaclesHit == 0),
    hint: (_) => 'Finish a run without hitting anything',
  ),
  GameBadge(
    id: 'perfect_speller',
    name: 'Perfect Speller',
    group: BadgeGroup.skiing,
    icon: Icons.auto_awesome_rounded,
    color: Color(0xFFFF9F1C),
    goals: const [1],
    measure: (f) => _done(
      f.finished && f.courseLength > 0 && f.wordsRight >= f.courseLength,
    ),
    hint: (_) => 'Spell every word in a run right',
  ),
  GameBadge(
    id: 'all_the_snowflakes',
    name: 'All the Snowflakes',
    group: BadgeGroup.skiing,
    icon: Icons.cloudy_snowing,
    color: Color(0xFF1E9EE0),
    goals: const [1],
    measure: (f) => _done(
      f.finished && f.snowflakesOffered > 0 && f.snowflakesMissed == 0,
    ),
    hint: (_) => 'Grab every snowflake in a run',
  ),
  GameBadge(
    id: 'big_air',
    name: 'Big Air',
    group: BadgeGroup.skiing,
    icon: Icons.rocket_launch_rounded,
    color: Color(0xFF1E78E0),
    goals: const [50, 80, 110],
    measure: (f) => f.longestJump,
    hint: (goal) => 'Jump $goal ft',
  ),
  GameBadge(
    id: 'speedy',
    name: 'Speedy Skis',
    group: BadgeGroup.skiing,
    icon: Icons.speed_rounded,
    color: Color(0xFFE0283A),
    goals: const [35, 45, 60],
    measure: (f) => f.topSpeed,
    hint: (goal) => 'Go $goal mph',
  ),
  // ── Spelling ──
  GameBadge(
    id: 'hot_streak',
    name: 'Hot Streak',
    group: BadgeGroup.spelling,
    icon: Icons.local_fire_department_rounded,
    color: Color(0xFFFF6A3D),
    goals: const [5, 10, 15],
    measure: (f) => f.bestStreak,
    hint: (goal) => 'Spell $goal words right in a row',
  ),
  GameBadge(
    id: 'word_wizard',
    name: 'Word Wizard',
    group: BadgeGroup.spelling,
    icon: Icons.school_rounded,
    color: Color(0xFF7B4DDB),
    goals: const [10, 25, 50],
    measure: (f) => f.wordsMastered,
    hint: (goal) => 'Master $goal words',
  ),
  GameBadge(
    id: 'comeback_kid',
    name: 'Comeback Kid',
    group: BadgeGroup.spelling,
    icon: Icons.replay_rounded,
    color: Color(0xFF1E9E8F),
    goals: const [1],
    measure: (f) => _done(f.comebacks > 0),
    hint: (_) => 'Get a word right after missing it in the same run',
  ),
  GameBadge(
    id: 'test_ready',
    name: 'Test Ready',
    group: BadgeGroup.spelling,
    icon: Icons.flag_rounded,
    color: Color(0xFFE0283A),
    goals: const [1],
    measure: (f) => _done(f.listReadyForTest),
    hint: (_) => 'Master every word in a spelling list before test day',
  ),
  // ── Collecting ──
  GameBadge(
    id: 'ski_buddy',
    name: 'Ski Buddy',
    group: BadgeGroup.collecting,
    icon: Icons.downhill_skiing_rounded,
    color: Color(0xFF1E78E0),
    goals: const [10, 25, 50],
    measure: (f) => f.runsPlayed,
    hint: (goal) => 'Play $goal runs',
  ),
  GameBadge(
    id: 'snowflake_collector',
    name: 'Snowflake Collector',
    group: BadgeGroup.collecting,
    icon: Icons.ac_unit_rounded,
    color: Color(0xFF55BDFF),
    goals: const [250, 1000, 2500],
    measure: (f) => f.snowflakesTotal,
    hint: (goal) => 'Collect $goal snowflakes',
  ),
  GameBadge(
    id: 'full_crew',
    name: 'Full Crew',
    group: BadgeGroup.collecting,
    icon: Icons.groups_rounded,
    color: Color(0xFF7B4DDB),
    goals: const [1],
    measure: (f) => _done(f.charactersUnlocked),
    hint: (_) => 'Unlock every character',
  ),
];

/// A badge reached at [level] (shown as new on the results screen).
typedef EarnedBadge = ({GameBadge badge, int level});

/// Saves the badges earned and how many runs have been played.
abstract interface class BadgeStore {
  /// Each badge's level, by id (badges not earned are left out).
  Future<Map<String, int>> levels();
  Future<void> saveLevels(Map<String, int> levels);

  Future<int> runsPlayed();
  Future<void> saveRunsPlayed(int runs);
}

/// Saves on the device with shared_preferences.
class DeviceBadgeStore implements BadgeStore {
  /// Bump the "v1" if the saved format ever changes.
  static const String levelsKey = 'badges_v1';
  static const String runsKey = 'runs_played_v1';

  @override
  Future<Map<String, int>> levels() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(levelsKey);
    if (raw == null) return {};
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      return {for (final e in map.entries) e.key: (e.value as num).toInt()};
    } on FormatException {
      return {};
    }
  }

  @override
  Future<void> saveLevels(Map<String, int> levels) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(levelsKey, jsonEncode(levels));
  }

  @override
  Future<int> runsPlayed() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(runsKey) ?? 0;
  }

  @override
  Future<void> saveRunsPlayed(int runs) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(runsKey, runs);
  }
}

/// Keeps everything in memory. Handy for tests.
class MemoryBadgeStore implements BadgeStore {
  MemoryBadgeStore([Map<String, int>? levels, this._runs = 0])
    : _levels = {...?levels};

  final Map<String, int> _levels;
  int _runs;

  @override
  Future<Map<String, int>> levels() async => {..._levels};

  @override
  Future<void> saveLevels(Map<String, int> levels) async => _levels
    ..clear()
    ..addAll(levels);

  @override
  Future<int> runsPlayed() async => _runs;

  @override
  Future<void> saveRunsPlayed(int runs) async => _runs = runs;
}

/// Hands out badges at the end of a run.
abstract final class BadgeBook {
  /// Counts the run, works out every badge's level from [facts] (which
  /// should leave [BadgeFacts.runsPlayed] at 0: it's filled in here), and
  /// saves any that went up. Returns the badges that went up, in the
  /// order they're shown. A badge never goes down.
  static Future<List<EarnedBadge>> award(
    BadgeStore store,
    BadgeFacts Function(int runsPlayed) facts,
  ) async {
    final runs = await store.runsPlayed() + 1;
    await store.saveRunsPlayed(runs);
    final f = facts(runs);
    final levels = await store.levels();
    final earned = <EarnedBadge>[];
    for (final badge in allBadges) {
      final level = badge.levelFor(f);
      if (level > (levels[badge.id] ?? 0)) {
        levels[badge.id] = level;
        earned.add((badge: badge, level: level));
      }
    }
    if (earned.isNotEmpty) await store.saveLevels(levels);
    return earned;
  }
}
