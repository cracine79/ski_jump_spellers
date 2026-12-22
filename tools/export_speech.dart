// Lists everything the game can say with the built-in words, as JSON, for
// tools/build_voice.py (which records it). NOT part of the app.
//
//   dart run tools/export_speech.dart
//
// ignore_for_file: avoid_print
//
// Prints {"words": [{"word": ..., "sentence": ...}], "hype": [...],
// "shouts": [...], "sample": {...}}.
import 'dart:convert';

import 'package:ski_jump_spellers/data/hype_lines.dart';
import 'package:ski_jump_spellers/data/sample_words.dart';

void main() {
  print(
    const JsonEncoder.withIndent('  ').convert({
      'words': [
        for (final w in sampleWords) {'word': w.word, 'sentence': w.sentence},
      ],
      // Each hype line is recorded up to "{word}": the word is its own clip.
      'hype': [
        for (final l in [...hypeLines, ...bonusHypeLines]) l.spoken,
      ],
      // Whole lines, said excitedly (the bonus jump landing).
      'shouts': bonusShouts,
    }),
  );
}
