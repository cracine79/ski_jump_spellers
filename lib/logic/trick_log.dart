import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../data/characters.dart';
import '../game/skier_moves.dart';

/// Every trick each character has ever landed, for the trick badges
/// (Signature Move, Superstar and Trick Collector).
abstract interface class TrickLog {
  /// Character id → the tricks they've landed (see [TrickBook.keyOf]).
  Future<Map<String, Set<String>>> load();
  Future<void> save(Map<String, Set<String>> tricks);
}

/// Saves on the device with shared_preferences.
class DeviceTrickLog implements TrickLog {
  /// Bump the "v1" if the saved format ever changes.
  static const String key = 'tricks_landed_v1';

  @override
  Future<Map<String, Set<String>>> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(key);
    if (raw == null) return {};
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      return {
        for (final e in map.entries)
          e.key: {for (final t in e.value as List<dynamic>) t.toString()},
      };
    } on Object {
      return {}; // Damaged data: start fresh rather than crash.
    }
  }

  @override
  Future<void> save(Map<String, Set<String>> tricks) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      key,
      jsonEncode({for (final e in tricks.entries) e.key: e.value.toList()}),
    );
  }
}

/// Keeps everything in memory. Handy for tests.
class MemoryTrickLog implements TrickLog {
  MemoryTrickLog([Map<String, Set<String>>? tricks]) : _tricks = {...?tricks};

  final Map<String, Set<String>> _tricks;

  @override
  Future<Map<String, Set<String>>> load() async => {
    for (final e in _tricks.entries) e.key: {...e.value},
  };

  @override
  Future<void> save(Map<String, Set<String>> tricks) async => _tricks
    ..clear()
    ..addAll(tricks);
}

/// Which tricks count, and how many characters have done what.
abstract final class TrickBook {
  /// A trick's name for collecting: its name without the "!", with every
  /// 360 counted as one (a plain 360 or a 360 into a grab).
  static String keyOf(Trick trick) {
    final name = trick.name.replaceAll('!', '');
    return name.startsWith('360') ? '360' : name;
  }

  /// The tricks every character can do.
  static const shared = [
    'TAIL GRAB',
    'SPREAD EAGLE',
    'IRON CROSS',
    '360',
    'BACKFLIP',
    '720',
  ];

  /// Every trick [character] can do: the shared ones and their own.
  /// (Not the bonus tricks: they're only on the bonus jump, so they
  /// don't count towards the trick badges.)
  static List<String> allFor(SkiCharacter character) => [
    ...shared,
    for (final t in character.tricks)
      if (!t.isBonus) keyOf(t.trick),
  ];

  /// Adds [landed] (this run's tricks) to [characterId]'s, saves, and
  /// returns everyone's.
  static Future<Map<String, Set<String>>> add(
    TrickLog log,
    String characterId,
    Set<String> landed,
  ) async {
    final tricks = await log.load();
    if (landed.isNotEmpty) {
      (tricks[characterId] ??= {}).addAll(landed);
      await log.save(tricks);
    }
    return tricks;
  }

  /// How many characters have landed one of their own tricks: an everyday
  /// one, or (with [superTricks]) a super one.
  static int withOwnTrick(
    Map<String, Set<String>> tricks, {
    bool superTricks = false,
  }) => characters.where((c) {
    final done = tricks[c.id] ?? const {};
    return c.tricks.any(
      (t) =>
          !t.isBonus &&
          t.isSuper == superTricks &&
          done.contains(keyOf(t.trick)),
    );
  }).length;

  /// How many characters have done every trick they can.
  static int withEveryTrick(Map<String, Set<String>> tricks) =>
      characters.where((c) {
        final done = tricks[c.id] ?? const {};
        return c.tricks.isNotEmpty && allFor(c).every(done.contains);
      }).length;
}
