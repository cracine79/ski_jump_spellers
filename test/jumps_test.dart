import 'dart:math';

import 'package:flame/game.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ski_jump_spellers/data/sample_words.dart';
import 'package:ski_jump_spellers/game/debug_tweaks.dart';
import 'package:ski_jump_spellers/game/components/jump_ramp.dart';
import 'package:ski_jump_spellers/game/game_settings.dart';
import 'package:ski_jump_spellers/game/ski_game.dart';
import 'package:ski_jump_spellers/logic/jump_round.dart';
import 'package:ski_jump_spellers/logic/word_flow.dart';
import 'package:ski_jump_spellers/models/spelling_word.dart';

import 'fakes.dart';

void main() {
  group('JumpRound', () {
    test('always 3 jumps, one per lane, and no closed lanes', () {
      for (final word in sampleWords) {
        final round = JumpRound.create(word);
        expect(round.options.length, 3, reason: word.word);
        expect(round.closedLanes, isEmpty, reason: word.word);
      }
    });

    test('a word with only 2 options closes the spare lane', () {
      final word = sampleWords.first;
      final short = SpellingWord(
        word: word.word,
        definition: word.definition,
        phonetic: word.phonetic,
        sentence: word.sentence,
        game: WordGame(
          display: word.game.display,
          missing: word.game.missing,
          options: word.game.options.take(2).toList(),
          pattern: word.game.pattern,
          difficulty: 1,
        ),
      );
      for (var seed = 0; seed < 20; seed++) {
        final round = JumpRound.create(short, random: Random(seed));
        expect(round.options.length, 2);
        expect(round.closedLanes, hasLength(1));
        final closed = round.closedLanes.single;
        final nearest = round.nearestOpenLane(closed);
        expect(nearest, isNot(closed));
        expect((nearest - closed).abs(), 1);
      }
    });

    test('exactly one correct option; options and lanes all different', () {
      for (final word in sampleWords) {
        final round = JumpRound.create(word);
        final correct = round.options.where((o) => o.isCorrect).toList();
        expect(correct.single.letters, word.game.missing);
        expect(
          round.options.map((o) => o.letters).toSet().length,
          round.options.length,
        );
        expect(
          round.options.map((o) => o.lane).toSet().length,
          round.options.length,
        );
        for (final o in round.options) {
          expect(word.game.options, contains(o.letters));
          expect(o.lane, inInclusiveRange(0, 2));
        }
      }
    });

    test('the correct option moves around between rounds', () {
      final word = sampleWords.firstWhere((w) => w.game.difficulty == 2);
      final random = Random(1);
      final lanes = {
        for (var i = 0; i < 40; i++)
          JumpRound.create(
            word,
            random: random,
          ).options.firstWhere((o) => o.isCorrect).lane,
      };
      expect(lanes, hasLength(3));
    });
  });

  testWidgets('jumps arrive after the lead time, speeding up into them', (
    tester,
  ) async {
    // No obstacles: a bump would slow us down and spoil the check.
    DebugTweaks.obstacleDensity.value = 0;
    addTearDown(DebugTweaks.reset);
    final flow = WordFlow(
      speaker: FakeSpeaker(),
      sounds: FakeSounds(),
      words: sampleWords,
      bannerLead: Duration.zero,
      pauseBeforeSentence: Duration.zero,
    );
    addTearDown(flow.dispose);
    final game = SkiGame(wordFlow: flow);
    await tester.pumpWidget(MaterialApp(home: GameWidget(game: game)));

    double? wordShownAt, arrivedAt;
    double slowest = 1, fastest = 1;
    var ramps = <JumpRamp>[];
    var sawRampsComeIntoView = false;

    for (var i = 0; i < 60 * 14 && arrivedAt == null; i++) {
      await tester.pump(const Duration(microseconds: 16667));
      if (wordShownAt == null && flow.phase == JumpPhase.showingWord) {
        wordShownAt = game.time;
      }
      if (ramps.isEmpty) {
        ramps = game.descendants().whereType<JumpRamp>().toList();
        if (ramps.isNotEmpty) {
          // Jumps start out of sight, beyond the top of the screen.
          expect(game.roundDepth!, greaterThan(game.farDepth));
          expect(ramps.length, 3);
        }
      }
      final d = game.roundDepth;
      if (d != null) {
        if (d < game.farDepth) sawRampsComeIntoView = true;
        slowest = min(slowest, game.speedFactor);
        fastest = max(fastest, game.speedFactor);
        if (d <= 1) arrivedAt = game.time;
      }
    }

    expect(ramps, isNotEmpty);
    expect(sawRampsComeIntoView, isTrue);
    expect(
      arrivedAt! - wordShownAt!,
      closeTo(GameSettings.jumpLeadSeconds, GameSettings.jumpLeadSeconds * 0.1),
    );
    expect(slowest, greaterThan(0.99)); // Never slowed down for them.
    expect(fastest, greaterThan(1.1)); // Sped up into takeoff.
  });
}
