import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/sample_words.dart';
import '../data/word_categories.dart';

/// Which shelf a badge sits on in the Trophies screen.
enum BadgeGroup {
  skiing('Skiing'),
  spelling('Spelling'),
  // The Mountains: one shelf per grade, its categories and its champ.
  bunnyHill('Bunny Hill'),
  blueRun('Blue Run'),
  blackDiamond('Black Diamond'),
  doubleBlack('Double Black'),
  collecting('Collecting'),
  secrets('Secrets');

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
    this.masteredWords = const {},
    this.signatureCharacters = 0,
    this.superstarCharacters = 0,
    this.trickCollectorCharacters = 0,
    this.superTricks = 0,
    this.longestWordRight = 0,
    this.masteredAfterMisses = false,
    this.categoriesPlayed = 0,
    this.homeworkRuns = 0,
    this.bestDayStreak = 0,
    this.allThemesOwned = false,
    this.charactersFinishedWith = 0,
    this.characterId = '',
    this.wipeouts = 0,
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

  /// Words ever mastered (even if missed since), in all lists and the
  /// built-in words.
  final int wordsMastered;

  /// Every word in the spelling list being played is mastered, on or
  /// before its test day.
  final bool listReadyForTest;

  /// Runs played, this one included.
  final int runsPlayed;

  /// Every character unlocked.
  final bool charactersUnlocked;
  final int snowflakesTotal;

  /// Every word ever mastered (even if missed since), in all lists and
  /// the built-in words.
  final Set<String> masteredWords;

  /// Characters who've ever landed one of their own everyday tricks, one
  /// of their own super tricks, and every trick they can do.
  final int signatureCharacters;
  final int superstarCharacters;
  final int trickCollectorCharacters;

  /// Super tricks landed this run.
  final int superTricks;

  /// The most letters in a word spelled right this run.
  final int longestWordRight;

  /// A word missed 3 or more times has been mastered.
  final bool masteredAfterMisses;

  /// Over all runs: categories played, runs with a typed list, the most
  /// days played in a row, and characters who've finished a run.
  final int categoriesPlayed;
  final int homeworkRuns;
  final int bestDayStreak;
  final int charactersFinishedWith;

  /// Every Shop theme is owned.
  final bool allThemesOwned;

  /// Who skied this run, and how many times they wiped out.
  final String characterId;
  final int wipeouts;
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
    this.secret = false,
    this.tips = const {},
  });

  /// A tip for the next level, shown once [level] is reached (when the
  /// badge is earned at that level, and on the Trophies screen until the
  /// next level), keyed by level.
  final Map<int, String> tips;

  /// The tip to show at [level], if any (none once it's maxed out).
  String? tipAt(int level) => level >= levels ? null : tips[level];

  /// Hidden ("???") until it's earned.
  final bool secret;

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

  /// What the Trophies screen shows: a secret badge not yet earned keeps
  /// its name, picture and how to earn it hidden.
  bool hiddenAt(int level) => secret && level == 0;
  String shownName(int level) => hiddenAt(level) ? '???' : name;
  IconData shownIcon(int level) =>
      hiddenAt(level) ? Icons.question_mark_rounded : icon;
  String shownHint(num goal, int level) =>
      hiddenAt(level) ? 'A secret! Keep playing to find it.' : hint(goal);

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
/// over 110 ft at about 60 mph (up to about 67 mph on a 20-word run).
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
    id: 'signature_move',
    name: 'Signature Move',
    group: BadgeGroup.skiing,
    icon: Icons.star_rounded,
    color: Color(0xFFE0283A),
    goals: const [1, 3, 6],
    measure: (f) => f.signatureCharacters,
    hint: (goal) => goal == 1
        ? "Land a character's very own trick"
        : 'Land the very own trick of $goal characters',
  ),
  GameBadge(
    id: 'superstar',
    name: 'Superstar',
    group: BadgeGroup.skiing,
    icon: Icons.stars_rounded,
    color: Color(0xFFFF9F1C),
    goals: const [1, 3, 6],
    measure: (f) => f.superstarCharacters,
    hint: (goal) => goal == 1
        ? "Land a character's very own super trick"
        : 'Land the very own super trick of $goal characters',
  ),
  GameBadge(
    id: 'trick_collector',
    name: 'Trick Collector',
    group: BadgeGroup.skiing,
    icon: Icons.collections_bookmark_rounded,
    color: Color(0xFF7B4DDB),
    goals: const [1, 3, 6],
    measure: (f) => f.trickCollectorCharacters,
    hint: (goal) => goal == 1
        ? 'Do every trick one character can do'
        : 'Do every trick of $goal characters',
  ),
  GameBadge(
    id: 'triple_super',
    name: 'Triple Super',
    group: BadgeGroup.skiing,
    icon: Icons.bolt_rounded,
    color: Color(0xFFFFC928),
    goals: const [3],
    measure: (f) => f.superTricks,
    hint: (_) => 'Land 3 super tricks in one run',
  ),
  GameBadge(
    id: 'long_haul',
    name: 'Long Haul',
    group: BadgeGroup.skiing,
    icon: Icons.route_rounded,
    color: Color(0xFF1E78E0),
    goals: const [10, 15, 20],
    measure: (f) => f.finished ? f.courseLength : 0,
    hint: (goal) => 'Finish a run of $goal words',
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
    measure: (f) =>
        _done(f.finished && f.snowflakesOffered > 0 && f.snowflakesMissed == 0),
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
    // A perfect 5-word run tops out near 46 mph (about 50 with lots of
    // snowflakes); the fastest anything goes is about 67 mph, on the last
    // jumps of a near-perfect 20-word run.
    goals: const [40, 50, 65],
    measure: (f) => f.topSpeed,
    hint: (goal) => 'Go $goal mph',
    tips: const {2: 'Longer runs go faster!'},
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
  GameBadge(
    id: 'trail_explorer',
    name: 'Trail Explorer',
    group: BadgeGroup.spelling,
    icon: Icons.explore_rounded,
    color: Color(0xFF34B54A),
    goals: const [5, 11, 22],
    measure: (f) => f.categoriesPlayed,
    hint: (goal) =>
        goal == 22 ? 'Play every category' : 'Play $goal different categories',
  ),
  GameBadge(
    id: 'big_word_boss',
    name: 'Big Word Boss',
    group: BadgeGroup.spelling,
    icon: Icons.text_fields_rounded,
    color: Color(0xFF1E78E0),
    goals: const [10],
    measure: (f) => f.longestWordRight,
    hint: (_) => 'Spell a word with 10 or more letters',
  ),
  GameBadge(
    id: 'never_give_up',
    name: 'Never Give Up',
    group: BadgeGroup.spelling,
    icon: Icons.fitness_center_rounded,
    color: Color(0xFFE0283A),
    goals: const [1],
    measure: (f) => _done(f.masteredAfterMisses),
    hint: (_) => 'Master a word you missed 3 times',
  ),
  GameBadge(
    id: 'homework_hero',
    name: 'Homework Hero',
    group: BadgeGroup.spelling,
    icon: Icons.backpack_rounded,
    color: Color(0xFF7B4DDB),
    goals: const [5, 15, 30],
    measure: (f) => f.homeworkRuns,
    hint: (goal) => 'Play your own spelling list $goal times',
  ),
  GameBadge(
    id: 'snow_day_streak',
    name: 'Snow Day Streak',
    group: BadgeGroup.spelling,
    icon: Icons.calendar_month_rounded,
    color: Color(0xFF55BDFF),
    goals: const [3, 7, 14],
    measure: (f) => f.bestDayStreak,
    hint: (goal) => 'Play $goal days in a row',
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
  GameBadge(
    id: 'world_traveler',
    name: 'World Traveler',
    group: BadgeGroup.collecting,
    icon: Icons.travel_explore_rounded,
    color: Color(0xFF1E78E0),
    goals: const [1],
    measure: (f) => _done(f.allThemesOwned),
    hint: (_) => 'Unlock every Shop theme',
  ),
  GameBadge(
    id: 'team_player',
    name: 'Team Player',
    group: BadgeGroup.collecting,
    icon: Icons.diversity_3_rounded,
    color: Color(0xFF34B54A),
    goals: const [2, 4, 6],
    measure: (f) => f.charactersFinishedWith,
    hint: (goal) => 'Finish a run with $goal different characters',
  ),
  // ── Secrets ──
  GameBadge(
    id: 'yeti_sighting',
    name: 'Yeti Sighting',
    group: BadgeGroup.secrets,
    icon: Icons.visibility_rounded,
    color: Color(0xFF55BDFF),
    goals: const [1],
    measure: (f) => _done(f.characterId == 'yeti'),
    hint: (_) => 'Ski as the Yeti',
    secret: true,
  ),
  GameBadge(
    id: 'oopsie_daisy',
    name: 'Oopsie Daisy',
    group: BadgeGroup.secrets,
    icon: Icons.local_florist_rounded,
    color: Color(0xFFFF6A9A),
    goals: const [1],
    measure: (f) => _done(f.finished && f.wipeouts >= 2),
    hint: (_) => 'Wipe out twice and still finish the run',
    secret: true,
  ),
  // Earned on the start screen, not at the end of a run (see
  // BadgeBook.awardNow), so nothing in a run measures it.
  GameBadge(
    id: snowballSurpriseId,
    name: 'Snowball Surprise',
    group: BadgeGroup.secrets,
    icon: Icons.ac_unit_rounded,
    color: Color(0xFF7FC8FF),
    goals: const [1],
    measure: (_) => 0,
    hint: (_) => 'Leave the start screen alone for a minute',
    secret: true,
  ),
  ...mountainBadges,
];

/// The Mountains: a patch for each category (bronze, silver and gold for
/// mastering 5, 12 and all its words), a champ trophy for each grade
/// (master all its words), and Top of the World for all four.
final List<GameBadge> mountainBadges = [
  for (final grade in Mountain.all) ...[
    for (final c in wordCategories.where((c) => c.grade == grade.grade))
      GameBadge(
        id: 'category_${c.id}',
        name: c.name,
        group: grade.group,
        icon: Icons.flag_rounded,
        color: grade.color,
        goals: [5, 12, _categoryWords(c).length],
        measure: (f) =>
            _categoryWords(c).where(f.masteredWords.contains).length,
        hint: (goal) => goal >= _categoryWords(c).length
            ? 'Master all $goal ${c.name} words'
            : 'Master $goal ${c.name} words',
      ),
    GameBadge(
      id: 'mountain_${grade.grade}',
      name: '${grade.name} Champ',
      group: grade.group,
      icon: Icons.terrain_rounded,
      color: grade.color,
      goals: const [1],
      measure: (f) => _done(_allMastered(f, _gradeWords(grade.grade))),
      hint: (_) => 'Master every ${grade.ordinal} grade word',
    ),
  ],
  GameBadge(
    id: 'top_of_the_world',
    name: 'Top of the World',
    group: BadgeGroup.doubleBlack,
    icon: Icons.public_rounded,
    color: const Color(0xFFF5A623),
    goals: const [1],
    measure: (f) =>
        _done(Mountain.all.every((m) => _allMastered(f, _gradeWords(m.grade)))),
    hint: (_) => 'Master all four mountains',
  ),
];

/// A grade's mountain, as on the grade screen.
class Mountain {
  const Mountain(this.grade, this.name, this.ordinal, this.group, this.color);

  final int grade;
  final String name;
  final String ordinal;
  final BadgeGroup group;
  final Color color;

  static const all = [
    Mountain(1, 'Bunny Hill', '1st', BadgeGroup.bunnyHill, Color(0xFF2EA043)),
    Mountain(2, 'Blue Run', '2nd', BadgeGroup.blueRun, Color(0xFF1E6FD9)),
    Mountain(
      3,
      'Black Diamond',
      '3rd',
      BadgeGroup.blackDiamond,
      Color(0xFF2B2F3A),
    ),
    Mountain(
      4,
      'Double Black',
      '4th',
      BadgeGroup.doubleBlack,
      Color(0xFF7B4DDB),
    ),
  ];
}

List<String> _categoryWords(WordCategory c) => [
  for (final w in sampleWords)
    if (c.patterns.contains(w.game.pattern)) w.word,
];

List<String> _gradeWords(int grade) => [
  for (final w in sampleWords)
    if (categoryFor(w.game.pattern)?.grade == grade) w.word,
];

bool _allMastered(BadgeFacts f, List<String> words) =>
    words.isNotEmpty && words.every(f.masteredWords.contains);

/// The secret badge for the snowball thrown at an idle start screen.
const snowballSurpriseId = 'snowball_surprise';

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

  /// Gives the one-level badge [id] straight away (for badges earned
  /// outside a run). Returns it if it's new, or null if it was already
  /// earned.
  static Future<GameBadge?> awardNow(BadgeStore store, String id) async {
    final levels = await store.levels();
    if ((levels[id] ?? 0) > 0) return null;
    final badge = allBadges.firstWhere((b) => b.id == id);
    levels[id] = 1;
    await store.saveLevels(levels);
    return badge;
  }
}
