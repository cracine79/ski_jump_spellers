import 'package:flame/game.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ski_jump_spellers/data/hype_lines.dart';
import 'package:ski_jump_spellers/data/sample_words.dart';
import 'package:ski_jump_spellers/game/components/confetti.dart';
import 'package:ski_jump_spellers/game/components/finish_line.dart';
import 'package:ski_jump_spellers/game/components/fireworks.dart';
import 'package:ski_jump_spellers/game/components/scenery.dart';
import 'package:ski_jump_spellers/game/course_finish.dart';
import 'package:ski_jump_spellers/game/jump_director.dart';
import 'package:ski_jump_spellers/game/ski_game.dart';
import 'package:ski_jump_spellers/logic/reaction.dart';
import 'package:ski_jump_spellers/logic/run_stats.dart';
import 'package:ski_jump_spellers/logic/word_flow.dart';

import 'fakes.dart';

/// A game with a silent voice and a short course.
Future<(SkiGame, WordFlow, FakeSounds)> _start(
  WidgetTester tester,
  RunStats stats,
) async {
  final sounds = FakeSounds();
  final flow = WordFlow(
    speaker: FakeSpeaker(),
    sounds: sounds,
    words: sampleWords,
    bannerLead: Duration.zero,
    pauseBeforeSentence: Duration.zero,
  );
  addTearDown(flow.dispose);
  final game = SkiGame(wordFlow: flow, stats: stats);
  await tester.pumpWidget(MaterialApp(home: GameWidget(game: game)));
  return (game, flow, sounds);
}

/// Runs frames until [done], steering onto the right (or a wrong) jump
/// whenever there is one.
Future<void> _play(
  WidgetTester tester,
  SkiGame game,
  bool Function() done, {
  bool right = true,
  bool Function()? rightNow,
  void Function()? eachFrame,
  int maxFrames = 60 * 40,
}) async {
  for (var i = 0; i < maxFrames && !done(); i++) {
    final round = game.jumps.round;
    if (round != null && game.jumps.canSteer) {
      game.skier.lane = round.options
          .firstWhere((o) => o.isCorrect == (rightNow?.call() ?? right))
          .lane;
    }
    eachFrame?.call();
    await tester.pump(const Duration(microseconds: 16667));
  }
  expect(done(), isTrue, reason: 'timed out');
}

void main() {
  testWidgets('after the last word: through the finish arch to the results', (
    tester,
  ) async {
    final stats = RunStats(courseLength: 2);
    final (game, flow, sounds) = await _start(tester, stats);

    // One wrong, so it isn't a perfect run (that brings a bonus word).
    await _play(
      tester,
      game,
      () => game.finish.started,
      rightNow: () => stats.wordsTried > 0,
    );
    await tester.pump(const Duration(microseconds: 16667)); // Arch added.
    expect(stats.wordsTried, 2);
    expect(flow.jumpCount, 2); // No third word.
    expect(flow.phase, JumpPhase.idle); // The word is cleared away.
    expect(game.descendants().whereType<FinishArch>(), hasLength(1));
    expect(game.descendants().whereType<FinishStripe>(), hasLength(1));
    expect(stats.ended, isFalse);

    // On the way: no scenery in the crowd's space, no more jumps.
    var archPriorityBefore = 0;
    await _play(
      tester,
      game,
      () => game.finish.crossed,
      eachFrame: () {
        for (final s in game.sceneryLayer.children.whereType<Scenery>()) {
          expect(game.finish.inClearSpace(s.worldZ), isFalse);
        }
        expect(game.jumps.stage, JumpStage.none);
        final arch = game.descendants().whereType<FinishArch>().firstOrNull;
        if (arch != null) archPriorityBefore = arch.priority;
      },
    );

    // Through the arch: confetti, cheering, arms up.
    await tester.pump(const Duration(microseconds: 16667));
    expect(game.skier.isCelebrating, isTrue);
    expect(game.reaction.mood, Mood.celebrating);
    expect(sounds.cheers, 1);
    expect(game.descendants().whereType<Confetti>(), hasLength(1));
    expect(stats.bonusWordRight, isNull); // No bonus word.
    expect(archPriorityBefore, lessThan(game.skier.priority)); // Behind...
    await tester.pump(const Duration(milliseconds: 200));
    final arch = game.descendants().whereType<FinishArch>().first;
    expect(arch.priority, greaterThan(game.skier.priority)); // ...then over.

    // Then the results.
    await _play(tester, game, () => stats.ended, maxFrames: 60 * 4);
    expect(stats.finishedCourse, isTrue);
    expect(game.finish.stage, FinishStage.done);
    expect(flow.jumpCount, 2);
  });

  testWidgets('a wrong last word still finishes if lives are left', (
    tester,
  ) async {
    final stats = RunStats(courseLength: 1, startingLives: 3);
    final (game, flow, _) = await _start(tester, stats);

    await _play(tester, game, () => stats.ended, right: false);
    expect(stats.lives, 2);
    expect(stats.finishedCourse, isTrue);
    expect(game.skier.isCelebrating, isTrue);
    expect(flow.jumpCount, 1);
  });

  testWidgets('running out of lives ends the run early, with no finish', (
    tester,
  ) async {
    final stats = RunStats(courseLength: 5, startingLives: 1);
    final (game, flow, sounds) = await _start(tester, stats);

    await _play(tester, game, () => stats.ended, right: false);
    expect(stats.wordsTried, 1);
    expect(stats.finishedCourse, isFalse);
    expect(game.finish.started, isFalse);
    expect(game.descendants().whereType<FinishArch>(), isEmpty);
    expect(sounds.cheers, 0);
    expect(flow.jumpCount, 1);
  });

  group('bonus word', () {
    testWidgets('a perfect run brings a bonus word, a picked trick, then '
        'the finish', (tester) async {
      final stats = RunStats(courseLength: 2, startingLives: 3);
      final (game, flow, sounds) = await _start(tester, stats);

      await _play(
        tester,
        game,
        () => flow.isBonus && flow.phase == JumpPhase.showingWord,
      );
      expect(stats.wordsTried, 2);
      expect(stats.perfectRun, isTrue);
      expect(flow.jumpCount, 3);
      expect(game.finish.started, isFalse);
      expect(sounds.cheers, 1); // "PERFECT RUN!"
      // Not one of the course's words.
      final played = flow.manager.answers.map((a) => a.word).toSet();
      expect(played, isNot(contains(flow.word!.word)));

      // Spelled right: the trick buttons come up, and the skier hangs.
      await _play(tester, game, () => game.trickChoices.value != null);
      expect(stats.bonusWordRight, isTrue);
      expect(game.jumps.choosingTrick, isTrue);
      expect(game.jumps.timeScale, JumpDirector.choiceSlowMotion);
      final choices = game.trickChoices.value!;
      expect(choices, hasLength(3));
      final height = game.skier.airHeight;
      await tester.pump(const Duration(milliseconds: 500));
      expect(game.skier.airHeight, closeTo(height, 0.01));

      game.pickTrick(choices.first);
      expect(game.trickChoices.value, isNull);
      expect(game.jumps.choosingTrick, isFalse);
      expect(stats.superTricks, 1);
      // It hangs at the top a while longer, doing the trick.
      expect(game.jumps.performingTrick, isTrue);
      final top = game.skier.airHeight;
      await tester.pump(const Duration(milliseconds: 800));
      expect(game.jumps.performingTrick, isTrue);
      expect(game.skier.airHeight, closeTo(top, 0.01));
      await _play(tester, game, () => !game.jumps.performingTrick);

      await _play(tester, game, () => stats.ended);
      expect(stats.finishedCourse, isTrue);
      expect(stats.lives, 3);
      expect(stats.wordsTried, 2); // The bonus isn't one of the course's.
      expect(stats.bonusPoints, 300);
      expect(
        stats.totalScore,
        stats.score + stats.snowflakePoints + stats.bonusPoints,
      );
      expect(flow.manager.answers, hasLength(2)); // Not in the history.
      expect(flow.jumpCount, 3);
    });

    testWidgets('the bonus jump: its own voice line, the word tucked up, '
        'fireworks, a clear hill and a champion finish', (tester) async {
      final stats = RunStats(courseLength: 1);
      final (game, flow, sounds) = await _start(tester, stats);
      final speaker = flow.speaker as FakeSpeaker;

      await _play(
        tester,
        game,
        () => flow.isBonus && flow.phase == JumpPhase.showingWord,
      );
      final word = flow.word!.word;
      final bonusSaid = [for (final l in bonusHypeLines) l.spokenFor(word)];
      expect(speaker.spoken.where(bonusSaid.contains), hasLength(1));

      // Spelled right: the word glides up out of the way.
      await _play(tester, game, () => game.trickChoices.value != null);
      expect(game.jumps.victoryLap, isTrue);
      await tester.pump(const Duration(milliseconds: 300));
      expect(game.wordSign!.docking, isTrue);
      expect(game.world.children.whereType<Fireworks>(), isEmpty);

      game.pickTrick(game.trickChoices.value!.first);
      await tester.pump(const Duration(microseconds: 16667));
      expect(game.world.children.whereType<Fireworks>(), hasLength(1));

      // No obstacles from here to the finish.
      var obstacles = 0;
      await _play(
        tester,
        game,
        () => game.finish.started,
        eachFrame: () => obstacles += game.obstacles.waiting.length,
      );
      expect(obstacles, 0);
      expect(speaker.spoken.where(bonusShouts.contains), hasLength(1));
      await tester.pump(const Duration(microseconds: 16667));
      final arch = game.world.children.whereType<FinishArch>().single;
      expect(arch.champion, isTrue);
      expect(arch.title, 'CHAMPION!');

      await _play(tester, game, () => stats.ended);
      expect(sounds.fanfares, 1);
      expect(sounds.fireworks, greaterThan(2));
      expect(sounds.cheers, greaterThan(3));
      // The fireworks wind down once the results are up.
      await _play(
        tester,
        game,
        () => game.world.children.whereType<Fireworks>().isEmpty,
        maxFrames: 60 * 4,
      );
    });

    testWidgets('missing the bonus word costs nothing', (tester) async {
      final stats = RunStats(courseLength: 2, startingLives: 3);
      final (game, flow, sounds) = await _start(tester, stats);

      await _play(
        tester,
        game,
        () => stats.ended,
        rightNow: () => !flow.isBonus,
        maxFrames: 60 * 90,
      );
      expect(stats.bonusWordRight, isFalse);
      expect(stats.bonusPoints, 0);
      expect(stats.lives, 3);
      expect(stats.finishedCourse, isTrue);
      expect(game.skier.isCelebrating, isTrue);
      expect(flow.manager.missedThisRun, isEmpty);
      // No fireworks or champion finish without the bonus word.
      expect(sounds.fanfares, 0);
      expect(sounds.fireworks, 0);
      expect(game.jumps.victoryLap, isTrue); // (Still a clear hill.)
    });

    testWidgets('a trick is picked anyway after a few seconds', (tester) async {
      final stats = RunStats(courseLength: 1);
      final (game, _, _) = await _start(tester, stats);

      await _play(tester, game, () => game.trickChoices.value != null);
      await _play(
        tester,
        game,
        () => game.trickChoices.value == null,
        maxFrames: 60 * 7,
      );
      expect(game.jumps.choosingTrick, isFalse);
      expect(stats.superTricks, 1);
      await _play(tester, game, () => stats.ended);
      expect(stats.finishedCourse, isTrue);
    });

    testWidgets('a run with a mistake gets no bonus word', (tester) async {
      final stats = RunStats(courseLength: 2, startingLives: 3);
      final (game, flow, _) = await _start(tester, stats);

      await _play(
        tester,
        game,
        () => stats.ended,
        rightNow: () => stats.wordsTried > 0,
      );
      expect(flow.jumpCount, 2);
      expect(stats.bonusWordRight, isNull);
    });
  });
}
