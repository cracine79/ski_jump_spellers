import 'package:flame/game.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ski_jump_spellers/data/sample_words.dart';
import 'package:ski_jump_spellers/game/debug_tweaks.dart';
import 'package:ski_jump_spellers/game/game_settings.dart';
import 'package:ski_jump_spellers/game/jump_director.dart';
import 'package:ski_jump_spellers/game/ski_game.dart';
import 'package:ski_jump_spellers/logic/run_stats.dart';
import 'package:ski_jump_spellers/logic/word_flow.dart';

import 'fakes.dart';

/// Which phase may follow which. Anything else is a bug.
const _next = {
  JumpPhase.idle: {JumpPhase.announcing},
  JumpPhase.announcing: {JumpPhase.speaking},
  JumpPhase.speaking: {JumpPhase.showingWord},
  JumpPhase.showingWord: {JumpPhase.answered},
  JumpPhase.answered: {JumpPhase.result},
  JumpPhase.result: {JumpPhase.clearing},
  JumpPhase.clearing: {JumpPhase.idle},
};

void main() {
  tearDown(DebugTweaks.reset);

  testWidgets(
    '10 words in a row, 3 wrong: no word ever shows early or filled in',
    (tester) async {
      DebugTweaks.obstacleDensity.value = 0; // Keep the run predictable.
      final speaker = FakeSpeaker()..delay = const Duration(milliseconds: 700);
      final flow = WordFlow(
        speaker: speaker,
        sounds: FakeSounds(),
        words: sampleWords,
      );
      addTearDown(flow.dispose);
      final stats = RunStats(courseLength: 10, startingLives: 5);
      final game = SkiGame(wordFlow: flow, stats: stats);
      await tester.pumpWidget(MaterialApp(home: GameWidget(game: game)));

      const wrongWords = {2, 5, 8}; // Which words (1st = 1) to get wrong.

      // Phases only ever move forward, in order: checked on every change.
      var lastPhase = flow.phase;
      var words = 0;
      final badSteps = <String>[];
      flow.addListener(() {
        final phase = flow.phase;
        if (phase == lastPhase) return;
        if (!_next[lastPhase]!.contains(phase)) {
          badSteps.add('word ${flow.jumpCount}: $lastPhase → $phase');
        }
        if (phase == JumpPhase.announcing) words++;
        lastPhase = phase;
      });
      var framePhase = flow.phase;
      final shownWords = <String>[];
      double? resultFrom; // When the held word started (game seconds).
      final correctHolds = <double>[], wrongHolds = <double>[];
      var lastAnswer = Answer.none;

      for (var frame = 0; frame < 60 * 400; frame++) {
        if (game.finish.crossed) break;

        // Steer onto the right jump, or a wrong one for some words.
        final round = game.jumps.round;
        if (round != null && game.jumps.canSteer) {
          final right = !wrongWords.contains(flow.jumpCount);
          game.skier.lane = round.options
              .firstWhere((o) => o.isCorrect == right)
              .lane;
        }

        await tester.pump(const Duration(microseconds: 16667));
        final phase = flow.phase;
        final sign = game.wordSign!;

        if (phase != framePhase) {
          if (phase == JumpPhase.clearing && resultFrom != null) {
            final held = game.time - resultFrom;
            (lastAnswer == Answer.corrected ? wrongHolds : correctHolds).add(
              held,
            );
            resultFrom = null;
          }
          framePhase = phase;
        }

        // ANNOUNCE (and between words): the sign is completely gone.
        if (phase == JumpPhase.announcing ||
            phase == JumpPhase.speaking ||
            (phase == JumpPhase.idle && words > 0)) {
          expect(sign.drawnRect, isNull, reason: 'sign up during $phase');
          expect(sign.shownWord, isNull);
        }

        // SHOW GAP: the new word, always with an empty blank.
        if (phase == JumpPhase.showingWord) {
          expect(flow.answer, Answer.none);
          expect(flow.guess, isNull);
          expect(sign.shownWord, same(flow.word));
          expect(sign.shownAnswer, Answer.none);
          expect(sign.shownGuess, isNull);
          if (shownWords.isEmpty || shownWords.last != flow.word!.word) {
            shownWords.add(flow.word!.word);
          }
        }

        // Whenever the sign is up, it shows the flow's current word.
        if (sign.shownWord != null && phase != JumpPhase.clearing) {
          expect(sign.shownWord, same(flow.word));
        }

        // Time the RESULT holds: from touchdown (right) or from when the
        // right letters appear (wrong) until CLEAR.
        if (flow.answer != lastAnswer) {
          if (flow.answer == Answer.corrected) resultFrom = game.time;
          lastAnswer = flow.answer;
        }
        if (game.jumps.stage == JumpStage.landed &&
            game.jumps.lastLandingClean == true &&
            resultFrom == null &&
            phase == JumpPhase.result) {
          resultFrom = game.time;
        }
      }

      expect(badSteps, isEmpty);
      expect(game.finish.crossed, isTrue, reason: 'finished the course');
      expect(stats.wordsTried, 10);
      expect(stats.wordsRight, 7);
      expect(shownWords, hasLength(10));
      expect(correctHolds, hasLength(7));
      expect(wrongHolds, hasLength(3));
      for (final held in correctHolds) {
        expect(held, closeTo(GameSettings.wordHoldAfterCorrect, 0.1));
      }
      for (final held in wrongHolds) {
        expect(held, closeTo(GameSettings.wordHoldAfterWrong, 0.1));
      }

      flow.stop();
      await tester.pump(const Duration(seconds: 8));
    },
  );
}
