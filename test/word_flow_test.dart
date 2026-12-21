import 'package:flutter_test/flutter_test.dart';
import 'package:ski_jump_spellers/data/hype_lines.dart';
import 'package:ski_jump_spellers/data/sample_words.dart';
import 'package:ski_jump_spellers/logic/word_flow.dart';

import 'fakes.dart';

/// How many times [word] appears as a whole word in [text].
int _count(String text, String word) => RegExp(
  '\\b${RegExp.escape(word)}\\b',
  caseSensitive: false,
).allMatches(text).length;

/// Lets queued async work run until [flow] reaches [phase].
Future<void> _until(WordFlow flow, JumpPhase phase) async {
  for (var i = 0; i < 50 && flow.phase != phase; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  late FakeSpeaker speaker;
  late FakeSounds sounds;
  late WordFlow flow;

  setUp(() {
    speaker = FakeSpeaker();
    sounds = FakeSounds();
    flow = WordFlow(
      speaker: speaker,
      sounds: sounds,
      words: sampleWords,
      bannerLead: Duration.zero,
      pauseBeforeSentence: Duration.zero,
      fixedCorrectHold: Duration.zero,
      fixedWrongHold: Duration.zero,
      fadeOut: Duration.zero,
      pauseBeforeNext: Duration.zero,
    );
  });

  test(
    'a jump: whoosh, banner, hype line with the word, then the sentence',
    () async {
      final phases = <JumpPhase>[];
      final banners = <String?>[];
      flow.addListener(() {
        phases.add(flow.phase);
        banners.add(flow.banner);
      });

      await flow.startJump();
      final word = flow.word!;

      expect(sounds.whooshes, 1);
      expect(phases.first, JumpPhase.announcing);
      expect(phases.last, JumpPhase.showingWord);
      expect(banners.first, isIn(hypeLines.map((l) => l.banner)));
      expect(flow.banner, isNull); // Banner gone by the time the word shows.

      expect(speaker.spoken, hasLength(2));
      expect(speaker.spoken[0], contains(word.word));
      expect(speaker.spoken[1], word.sentence);

      // The word is said exactly twice: once in the hype line, once in the
      // sentence. Never a third time.
      expect(_count(speaker.spoken.join(' '), word.word), 2);
    },
  );

  test('replay says the word and the sentence again', () async {
    await flow.startJump();
    speaker.spoken.clear();

    await flow.replay();
    expect(speaker.spoken, [flow.word!.word, flow.word!.sentence]);
    expect(flow.phase, JumpPhase.showingWord);
  });

  test('replay does nothing before the word is showing', () async {
    await flow.replay();
    expect(speaker.spoken, isEmpty);
  });

  test("a new word can't start until the last one has cleared", () async {
    speaker.hold = true;
    final first = flow.startJump();
    await _until(flow, JumpPhase.speaking);
    final word = flow.word;
    final count = flow.jumpCount;

    await flow.startJump(); // Ignored: still announcing.
    expect(flow.jumpCount, count);
    expect(flow.word, same(word));

    speaker.hold = false;
    speaker.finishCurrent();
    await first;
    expect(flow.phase, JumpPhase.showingWord);
    expect(flow.word, same(word));
  });

  test('a word runs through every phase, strictly in order', () async {
    for (final right in [true, false]) {
      final phases = <JumpPhase>[];
      void listen() {
        if (phases.isEmpty || phases.last != flow.phase) phases.add(flow.phase);
      }

      flow.addListener(listen);
      await flow.startJump();
      final word = flow.word!;
      // SHOW GAP always starts with an empty blank.
      expect(flow.answer, Answer.none);
      expect(flow.guess, isNull);

      final wrong = word.game.options.firstWhere(
        (o) => !word.game.isCorrect(o),
      );
      flow.chooseLetters(right ? word.game.missing : wrong);
      flow.landLetters();
      if (right) {
        await flow.holdCorrect();
      } else {
        await flow.showCorrection();
      }
      flow.removeListener(listen);

      expect(phases, [
        JumpPhase.announcing,
        JumpPhase.speaking,
        JumpPhase.showingWord,
        JumpPhase.answered,
        JumpPhase.result,
        JumpPhase.clearing,
        JumpPhase.idle,
      ], reason: right ? 'right' : 'wrong');
      // CLEAR reset everything.
      expect(flow.word, isNull);
      expect(flow.guess, isNull);
      expect(flow.answer, Answer.none);
      expect(flow.banner, isNull);
    }
  });

  test(
    'the word shows after the hype line, while the sentence is said',
    () async {
      speaker.hold = true;
      final run = flow.startJump();
      await _until(flow, JumpPhase.speaking);
      expect(speaker.spoken, hasLength(1)); // The hype line.
      speaker.finishCurrent();
      await _until(flow, JumpPhase.showingWord);
      expect(flow.phase, JumpPhase.showingWord);
      for (var i = 0; i < 10; i++) {
        await Future<void>.delayed(Duration.zero);
      }
      // Now the sentence, with the word already up.
      expect(speaker.spoken, hasLength(2));
      expect(speaker.spoken.last, WordFlow.sentenceFor(flow.word!));
      expect(flow.phase, JumpPhase.showingWord);
      speaker.finishCurrent();
      await run;
    },
  );

  test('knows how long the voice goes on after the word shows', () async {
    speaker.delay = const Duration(milliseconds: 40);
    await flow.startJump();
    // The fake says every line takes 40 ms; no pause before the sentence.
    expect(flow.voiceAfterShown, const Duration(milliseconds: 40));
  });

  test('guesses a sentence\'s length from its words', () {
    final short = WordFlow.guessLength('I can jump.');
    final long = WordFlow.guessLength(
      'The playful puppy jumped over the big puddle in the yard today.',
    );
    expect(short, lessThan(long));
    expect(long.inMilliseconds, inInclusiveRange(6000, 9000));
  });

  test('the hold times come from the debug panel', () {
    final plain = WordFlow(
      speaker: speaker,
      sounds: sounds,
      words: sampleWords,
    );
    addTearDown(plain.dispose);
    expect(plain.correctHold, const Duration(seconds: 2));
    expect(plain.wrongHold, const Duration(milliseconds: 3500));
  });

  test('stop() silences the voice and cancels the sequence', () async {
    speaker.hold = true;
    final run = flow.startJump();
    await _until(flow, JumpPhase.speaking);
    flow.stop();
    speaker.finishCurrent();
    await run;
    expect(flow.phase, isNot(JumpPhase.showingWord));
    expect(speaker.stops, greaterThan(0));
  });

  group('answering', () {
    test('right letters: flying, then correct, nothing said', () async {
      await flow.startJump();
      final word = flow.word!;
      final said = speaker.spoken.length;

      flow.chooseLetters(word.game.missing);
      expect(flow.phase, JumpPhase.answered);
      expect(flow.answer, Answer.flying);
      expect(flow.guess, word.game.missing);

      flow.landLetters();
      expect(flow.answer, Answer.correct);
      expect(flow.phase, JumpPhase.result);
      await flow.showCorrection(); // Does nothing for a right answer.
      expect(flow.answer, Answer.correct);
      expect(speaker.spoken.length, said);
    });

    test(
      'wrong letters: wrong, then the right letters and the word once',
      () async {
        await flow.startJump();
        final word = flow.word!;
        final wrong = word.game.options.firstWhere(
          (o) => !word.game.isCorrect(o),
        );
        final said = speaker.spoken.length;

        flow.chooseLetters(wrong);
        flow.landLetters();
        expect(flow.answer, Answer.wrong);
        expect(flow.guess, wrong);

        final done = flow.showCorrection();
        expect(flow.answer, Answer.corrected);
        expect(flow.guess, word.game.missing);
        await done;
        expect(speaker.spoken.sublist(said), [word.word]);
        expect(flow.phase, JumpPhase.idle); // Then cleared.
      },
    );

    test('jumping in a lane with no jump counts as wrong', () async {
      await flow.startJump();
      flow.chooseLetters(null);
      flow.landLetters();
      expect(flow.answer, Answer.wrong);
      expect(flow.guess, isNull);
    });

    test(
      'no answering before the word shows, and replay is off after',
      () async {
        flow.chooseLetters('kn');
        expect(flow.answer, Answer.none);

        await flow.startJump();
        flow.chooseLetters(flow.word!.game.missing);
        final said = speaker.spoken.length;
        await flow.replay();
        expect(speaker.spoken.length, said);
      },
    );

    test('the next word starts with an empty gap', () async {
      await flow.startJump();
      flow.chooseLetters(flow.word!.game.missing);
      flow.landLetters();
      await flow.holdCorrect();
      await flow.startJump();
      expect(flow.answer, Answer.none);
      expect(flow.guess, isNull);
    });
  });

  test('the word is said exactly twice for every word and every line', () {
    for (final w in sampleWords) {
      for (var i = 0; i < 30; i++) {
        final spoken =
            '${flow.pickLine(w.word).spokenFor(w.word)} ${w.sentence}';
        expect(_count(spoken, w.word), 2, reason: spoken);
      }
    }
  });

  group('data', () {
    test('every hype line says {word} exactly once', () {
      for (final line in hypeLines) {
        expect('{word}'.allMatches(line.spoken).length, 1, reason: line.spoken);
      }
    });

    test('every sentence uses its word exactly once', () {
      for (final w in sampleWords) {
        expect(_count(w.sentence, w.word), 1, reason: w.sentence);
      }
    });
  });
}
