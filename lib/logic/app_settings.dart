import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/characters.dart';
import '../game/debug_tweaks.dart';

/// The player's settings, saved on the device: sound effects and music on
/// or off, how many words are in each course, which character they ski
/// as, and the reading voice.
///
/// Call [load] once when the app starts. After that, read and change the
/// values here; each change is saved straight away.
abstract final class AppSettings {
  static const String _soundKey = 'settings_sound_on_v1';
  static const String _wordsKey = 'settings_words_per_course_v1';
  static const String _debugKey = 'settings_debug_mode_v1';
  static const String _characterKey = 'settings_character_v1';
  static const String _musicKey = 'settings_music_on_v1';
  static const String _voiceKey = 'settings_voice_v1';
  static const String _gradeKey = 'settings_grade_v1';

  /// The background music on (true) or off. Separate from [soundOn].
  static final ValueNotifier<bool> musicOn = ValueNotifier(true);

  /// The id of the reading voice picked in Settings (see [Voices]), or
  /// empty to use the nicest voice on the device.
  static final ValueNotifier<String> voiceId = ValueNotifier('');

  /// The player's school grade, 1 to 4, asked on the first launch (0 until
  /// then). It picks which built-in words to start with.
  static final ValueNotifier<int> grade = ValueNotifier(0);

  /// The id of the character the player skis as (see [characters]).
  static final ValueNotifier<String> characterId = ValueNotifier(
    characters.first.id,
  );

  /// The character the player skis as.
  static SkiCharacter get character => characterById(characterId.value);

  /// Sound effects on (true) or off. The voice that reads the words
  /// always stays on: the game can't be played without it.
  ///
  /// A [ValueNotifier], so buttons showing it redraw when it changes.
  static final ValueNotifier<bool> soundOn = ValueNotifier(true);

  /// Debug mode: shows the debug panel button (the bug) on the start
  /// screen. Only offered in debug builds (run from your computer); the
  /// version kids download never shows it, whatever this says.
  static final ValueNotifier<bool> debugMode = ValueNotifier(false);

  /// Words per course. The game reads it from [DebugTweaks.wordsPerCourse]
  /// (the debug panel changes the same value), so this just saves it.
  static ValueNotifier<int> get wordsPerCourse => DebugTweaks.wordsPerCourse;

  /// The fewest and most words a player can choose in Settings.
  static const int minWords = 5;
  static const int maxWords = 20;

  /// Reads the saved settings (if there are any).
  static Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    soundOn.value = prefs.getBool(_soundKey) ?? true;
    debugMode.value = prefs.getBool(_debugKey) ?? false;
    musicOn.value = prefs.getBool(_musicKey) ?? true;
    voiceId.value = prefs.getString(_voiceKey) ?? '';
    grade.value = prefs.getInt(_gradeKey) ?? 0;
    final words = prefs.getInt(_wordsKey);
    if (words != null) wordsPerCourse.value = words;
    characterId.value = characterById(
      prefs.getString(_characterKey) ?? characters.first.id,
    ).id;
  }

  static Future<void> setCharacter(SkiCharacter c) async {
    characterId.value = characterById(c.id).id;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_characterKey, characterId.value);
  }

  static Future<void> setSoundOn(bool on) async {
    soundOn.value = on;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_soundKey, on);
  }

  static Future<void> setMusicOn(bool on) async {
    musicOn.value = on;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_musicKey, on);
  }

  /// The home screen's speaker button: true when any sound (effects or
  /// music) is on.
  static bool get anySoundOn => soundOn.value || musicOn.value;

  /// The home screen's speaker button: turns sound effects and music both
  /// off, or both back on. (Settings still has a switch for each.)
  static Future<void> setAllSound(bool on) async {
    await setSoundOn(on);
    await setMusicOn(on);
  }

  static Future<void> setVoice(String id) async {
    voiceId.value = id;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_voiceKey, id);
  }

  static Future<void> setGrade(int value) async {
    grade.value = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_gradeKey, value);
  }

  static Future<void> setDebugMode(bool on) async {
    debugMode.value = on;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_debugKey, on);
  }

  static Future<void> setWordsPerCourse(int words) async {
    wordsPerCourse.value = words.clamp(minWords, maxWords);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_wordsKey, wordsPerCourse.value);
  }
}
