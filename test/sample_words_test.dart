import 'package:flutter_test/flutter_test.dart';
import 'package:ski_jump_spellers/data/sample_words.dart';
import 'package:ski_jump_spellers/models/spelling_word.dart';

void main() {
  test('about 60 sample words, all different', () {
    expect(sampleWords.length, greaterThanOrEqualTo(60));
    expect(
      sampleWords.map((w) => w.word).toSet(),
      hasLength(sampleWords.length),
    );
  });

  for (final w in sampleWords) {
    test('"${w.word}" puzzle is consistent', () {
      // One "_", spells the word, 3 different options including the
      // answer, the wh → w rule, difficulty 1–3.
      expect(w.game.problems(w.word), isEmpty);
    });
  }

  test('problems() catches mistakes', () {
    List<String> check(String display, String missing, List<String> options) =>
        WordGame(
          display: display,
          missing: missing,
          options: options,
          pattern: 'test',
          difficulty: 2,
        ).problems('whale');
    expect(check('_ale', 'wh', ['wh', 'w', 'wr']), isEmpty);
    expect(check('__ale', 'wh', ['wh', 'w', 'wr']), isNotEmpty); // Two "_".
    expect(check('_ale', 'wh', ['wh', 'wr']), isNotEmpty); // Only 2.
    expect(check('_ale', 'wh', ['wh', 'hw', 'wr']), isNotEmpty); // No "w".
    expect(check('_le', 'wh', ['wh', 'w', 'wr']), isNotEmpty); // Not "whale".
  });

  test('the gap can be filled with letters of any length', () {
    final write = sampleWords.firstWhere((w) => w.word == 'write').game;
    expect(write.display, '_ite');
    expect(write.filledWith('r'), 'rite');
    expect(write.filledWith('whr'), 'whrite');
    expect(write.filledWith(write.missing), 'write');
  });

  test('toJson and fromJson round-trip', () {
    for (final w in sampleWords) {
      final copy = SpellingWord.fromJson(w.toJson());
      expect(copy.toJson(), w.toJson());
    }
  });
}
