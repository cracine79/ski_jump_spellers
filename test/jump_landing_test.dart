import 'package:flame/game.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ski_jump_spellers/data/sample_words.dart';
import 'package:ski_jump_spellers/game/components/flying_letters.dart';
import 'package:ski_jump_spellers/game/components/jump_ramp.dart';
import 'package:ski_jump_spellers/game/components/landing.dart';
import 'package:ski_jump_spellers/game/components/scenery.dart';
import 'package:ski_jump_spellers/game/components/skier.dart';
import 'package:ski_jump_spellers/game/jump_director.dart';
import 'package:ski_jump_spellers/game/ski_game.dart';
import 'package:ski_jump_spellers/logic/reaction.dart';
import 'package:ski_jump_spellers/logic/run_stats.dart';
import 'package:ski_jump_spellers/logic/word_flow.dart';
import 'package:ski_jump_spellers/models/spelling_word.dart';
import 'package:ski_jump_spellers/services/sound_effects.dart';

import 'fakes.dart';

/// Starts a game with a silent voice and returns it once the jumps are on
/// their way.
Future<SkiGame> _gameWithJumps(
  WidgetTester tester, {
  RunStats? stats,
  List<SpellingWord>? words,
}) async {
  final flow = WordFlow(
    speaker: FakeSpeaker(),
    sounds: FakeSounds(),
    words: words ?? sampleWords,
    bannerLead: Duration.zero,
    pauseBeforeSentence: Duration.zero,
  );
  addTearDown(flow.dispose);
  final game = SkiGame(wordFlow: flow, stats: stats);
  await tester.pumpWidget(MaterialApp(home: GameWidget(game: game)));
  await _until(tester, game, () => game.jumps.stage == JumpStage.approaching);
  return game;
}

Future<void> _until(
  WidgetTester tester,
  SkiGame game,
  bool Function() done, {
  int maxFrames = 60 * 20,
  void Function()? eachFrame,
}) async {
  for (var i = 0; i < maxFrames && !done(); i++) {
    eachFrame?.call();
    await tester.pump(const Duration(microseconds: 16667));
  }
  expect(done(), isTrue, reason: 'timed out');
}

void main() {
  testWidgets('changing lanes swooshes', (tester) async {
    final game = await _gameWithJumps(tester);
    final sounds = game.wordFlow!.sounds as FakeSounds;
    final from = game.skier.lane;
    // Swipe towards an open lane next door.
    final right =
        from + 1 < SkiGame.laneCount && !game.jumps.laneClosed(from + 1);
    await tester.drag(
      find.byType(GameWidget<SkiGame>),
      Offset(right ? 160 : -160, 0),
    );
    await tester.pump();
    expect(game.skier.lane, isNot(from));
    expect(sounds.swooshes, 1);
    game.wordFlow!.stop();
    await tester.pump(const Duration(seconds: 8)); // Let its timers finish.
  });

  testWidgets('nothing exists beyond the ridge until takeoff', (tester) async {
    final game = await _gameWithJumps(tester);
    final crest = game.jumps.crestZ!;

    await _until(
      tester,
      game,
      () => game.jumps.stage == JumpStage.onRamp,
      eachFrame: () {
        // No scenery past the crest, and no landing yet.
        for (final s in game.sceneryLayer.children.whereType<Scenery>()) {
          expect(s.worldZ, lessThan(crest), reason: '${s.runtimeType}');
        }
        expect(game.descendants().whereType<LandingPatch>(), isEmpty);
      },
    );
  });

  testWidgets('the right jump gives a groomed run and a clean landing', (
    tester,
  ) async {
    final game = await _gameWithJumps(tester);
    final correct = game.jumps.round!.options.firstWhere((o) => o.isCorrect);

    double slowest = 1, maxPan = 0;
    var sawNervous = false;
    await _until(
      tester,
      game,
      () => game.jumps.stage == JumpStage.landed,
      eachFrame: () {
        if (game.jumps.canSteer) game.skier.lane = correct.lane;
        if (game.reaction.mood == Mood.nervous) sawNervous = true;
        slowest = slowest < game.jumps.timeScale
            ? slowest
            : game.jumps.timeScale;
        maxPan = maxPan > game.jumps.cameraPan ? maxPan : game.jumps.cameraPan;
      },
    );

    expect(game.jumps.chosen, same(correct));
    expect(game.jumps.lastLandingClean, isTrue);
    expect(sawNervous, isTrue); // Nervous as the jumps came.
    expect(game.reaction.mood, Mood.excited); // Then excited.
    expect(game.skier.isWipingOut, isFalse);
    // One big good landing across the whole slope.
    final patches = game.descendants().whereType<LandingPatch>().toList();
    expect(patches, hasLength(1));
    expect(patches.single.kind.isGood, isTrue);
    expect(patches.single.centerX, 0);
    expect(patches.single.width, greaterThan(game.laneWidth * 2.5));
    expect(slowest, lessThan(0.5)); // Slow motion at the top.
    expect(maxPan, greaterThan(0)); // The camera panned to the landing.
    expect(game.jumps.cameraPan, 0); // ...and came back.
    expect(game.descendants().whereType<JumpLetters>(), isEmpty); // Faded away.
    // Sounds: a takeoff, and a cheer with sparkles; no wipeout.
    final sounds = game.wordFlow!.sounds as FakeSounds;
    expect(sounds.takeoffs, 1);
    expect(sounds.corrects, 1);
    expect(sounds.wipeouts, isEmpty);
    game.wordFlow!.stop();
    await tester.pump(const Duration(seconds: 8)); // Let its timers finish.
  });

  testWidgets('a wrong jump wipes out in moguls or a snowbank', (tester) async {
    final game = await _gameWithJumps(tester);
    final wrong = game.jumps.round!.options.firstWhere((o) => !o.isCorrect);

    await _until(
      tester,
      game,
      () => game.jumps.stage == JumpStage.landed,
      eachFrame: () {
        if (game.jumps.canSteer) game.skier.lane = wrong.lane;
      },
    );

    expect(game.jumps.lastLandingClean, isFalse);
    expect(game.skier.isWipingOut, isTrue);
    expect(game.reaction.mood, Mood.dizzy);
    // Landed in the hazard behind that jump, with its sound.
    final kind = game.jumps.landingKind!;
    expect(kind.isGood, isFalse);
    final patch = game.descendants().whereType<LandingPatch>().single;
    expect(patch.kind, kind);
    // A wide patch the skier is standing in.
    final x = game.laneWorldX(wrong.lane);
    expect((x - patch.centerX).abs(), lessThan(patch.width / 2));
    final sounds = game.wordFlow!.sounds as FakeSounds;
    expect(sounds.hazards, [kind.sound]);
    // A bonk and a poof (unless the hazard's own sound is the poof), and
    // no cheer.
    expect(sounds.wipeouts, [kind.sound != HazardSound.poof]);
    expect(sounds.corrects, 0);
    expect(sounds.takeoffs, 1);

    // Back up on the skis, and the next word comes along.
    await _until(tester, game, () => game.jumps.stage == JumpStage.none);
    expect(game.skier.isWipingOut, isFalse);

    // The next word's announcement has begun; let its timers finish.
    game.wordFlow!.stop();
    await tester.pump(const Duration(seconds: 8));
  });

  testWidgets('right: letters fly in, word goes green, spin, speed boost', (
    tester,
  ) async {
    final game = await _gameWithJumps(tester);
    final flow = game.wordFlow!;
    final correct = game.jumps.round!.options.firstWhere((o) => o.isCorrect);
    void steer() {
      if (game.jumps.canSteer) game.skier.lane = correct.lane;
    }

    await _until(
      tester,
      game,
      () => game.jumps.stage == JumpStage.airborne,
      eachFrame: steer,
    );
    // Takeoff: the letters leave the sign.
    expect(flow.answer, Answer.flying);
    await tester.pump(const Duration(microseconds: 16667)); // Gets added.
    final flying = game.descendants().whereType<FlyingLetters>().toList();
    expect(flying.single.letters, correct.letters);

    // Still in the air when they land in the gap.
    await _until(tester, game, () => flow.answer != Answer.flying);
    expect(flow.answer, Answer.correct);
    expect(game.jumps.stage, JumpStage.airborne);

    // A trick fills the rest of the air time: every frame of it shows,
    // and it's on its last frame just before touchdown.
    final shown = <String>{};
    List<String>? trickFrames;
    var lastFrame = '';
    await _until(
      tester,
      game,
      () => game.jumps.stage == JumpStage.landed,
      eachFrame: () {
        final trick = game.skier.trick;
        if (trick != null) {
          trickFrames ??= [for (final k in trick.keys) k.$1];
          shown.add(game.skier.currentFrame);
          lastFrame = game.skier.currentFrame;
        }
      },
    );
    expect(trickFrames, isNotNull);
    expect(shown, containsAll(trickFrames!.toSet()));
    expect(lastFrame, trickFrames!.last);
    expect(game.skier.pose, SkierPose.landing); // Then lands cleanly.

    // Speeds up a little; the green word stays up, fades, and then the
    // next word.
    final jumpsBefore = flow.jumpCount;
    double fastest = 0;
    await _until(
      tester,
      game,
      () => flow.jumpCount > jumpsBefore,
      maxFrames: 60 * 4,
      eachFrame: () {
        fastest = fastest > game.speedFactor ? fastest : game.speedFactor;
      },
    );
    expect(fastest, greaterThan(1.1));
    flow.stop();
    await tester.pump(const Duration(seconds: 8));
  });

  testWidgets('wrong: red letters, wipeout, then the right spelling is said', (
    tester,
  ) async {
    final game = await _gameWithJumps(tester);
    final flow = game.wordFlow!;
    final speaker = flow.speaker as FakeSpeaker;
    final word = flow.word!;
    final wrong = game.jumps.round!.options.firstWhere((o) => !o.isCorrect);

    await _until(
      tester,
      game,
      () => game.jumps.stage == JumpStage.landed,
      eachFrame: () {
        if (game.jumps.canSteer) game.skier.lane = wrong.lane;
      },
    );
    expect(flow.answer, Answer.wrong);
    expect(flow.guess, wrong.letters);
    final said = speaker.spoken.length;

    // While picking themselves up: the right letters and the word, once.
    await _until(tester, game, () => flow.answer == Answer.corrected);
    expect(flow.guess, word.game.missing);
    await tester.pump();
    expect(speaker.spoken.sublist(said), [word.word]);

    // Slower for a bit after getting up...
    await _until(tester, game, () => !game.skier.isWipingOut);
    double fastest = 0;
    for (var i = 0; i < 60; i++) {
      fastest = fastest > game.speedFactor ? fastest : game.speedFactor;
      await tester.pump(const Duration(microseconds: 16667));
    }
    expect(
      fastest,
      lessThan(0.92),
    ); // (Some hazards are quicker to recover from.)
    // ...then, once the corrected word has been held and cleared, the
    // next word.
    final jumpsBefore = flow.jumpCount;
    await _until(
      tester,
      game,
      () => flow.jumpCount > jumpsBefore,
      maxFrames: 60 * 6,
    );
    flow.stop();
    await tester.pump(const Duration(seconds: 8));
  });

  testWidgets(
    'wrong, on a phone: the corrected long word is drawn big for its whole hold',
    (tester) async {
      // The iPhone 18 Pro's screen, and only the longest words.
      tester.view.physicalSize = const Size(402 * 3, 874 * 3);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final longest = sampleWords.where((w) => w.word.length >= 8).toList();
      final game = await _gameWithJumps(tester, words: longest);
      final flow = game.wordFlow!;
      final wrong = game.jumps.round!.options.firstWhere((o) => !o.isCorrect);
      final sign = game.wordSign!;

      var t = 0.0;
      double? corrected, fading;
      double widest = 0;
      await _until(
        tester,
        game,
        () => fading != null,
        maxFrames: 60 * 30,
        eachFrame: () {
          t += 1 / 60;
          if (game.jumps.canSteer) game.skier.lane = wrong.lane;
          if (sign.shownAnswer != Answer.corrected) return;
          if (sign.opacity == 1) {
            corrected ??= t;
            // Drawn every frame, and on screen.
            final drawn = sign.drawnRect;
            expect(drawn, isNotNull, reason: 'corrected word not drawn');
            expect(drawn!.left, greaterThanOrEqualTo(0));
            expect(drawn.right, lessThanOrEqualTo(402));
            widest = widest > drawn.width ? widest : drawn.width;
          } else if (corrected != null) {
            fading = t;
          }
        },
      );
      // Up for the whole hold (3.5s), and big: most of the screen.
      expect(fading! - corrected!, greaterThan(flow.wrongHold.inSeconds));
      expect(widest, greaterThan(402 * 0.7));
      await tester.pumpWidget(const SizedBox()); // Close the game.
      flow.stop();
      await tester.pump(const Duration(seconds: 8));
    },
  );
  testWidgets('floating letters are on screen as soon as the jumps are sent', (
    tester,
  ) async {
    final game = await _gameWithJumps(tester);
    // Let them pop in, while the jumps are still far out of sight.
    await tester.pump(const Duration(milliseconds: 700));
    expect(game.jumps.roundDepth!, greaterThan(game.farDepth));
    final letters = game.descendants().whereType<JumpLetters>().toList();
    expect(letters, hasLength(game.jumps.round!.options.length));
    for (final l in letters) {
      final spot = l.labelSpot!;
      expect(spot.center.dy, greaterThan(game.viewTop));
      expect(spot.center.dy, lessThan(game.skierY - 150));
      expect(
        spot.fontSize,
        greaterThan(24),
      ); // (Test font letters are extra wide.)
    }
    game.wordFlow!.stop();
    await tester.pump(const Duration(seconds: 8));
  });

  testWidgets('right answers score; the 5th in a row is a super trick', (
    tester,
  ) async {
    // Longer than 5 words, so the 5th jump isn't the finish.
    final stats = RunStats(courseLength: 10);
    final game = await _gameWithJumps(tester, stats: stats);
    final flow = game.wordFlow!;
    var supers = 0;
    for (var round = 0; round < 5; round++) {
      await _until(
        tester,
        game,
        () => game.jumps.stage == JumpStage.approaching,
      );
      final correct = game.jumps.round!.options.firstWhere((o) => o.isCorrect);
      final paceBefore = stats.pace;
      await _until(
        tester,
        game,
        () => game.jumps.stage == JumpStage.landed,
        eachFrame: () {
          if (game.jumps.canSteer) game.skier.lane = correct.lane;
          if (game.skier.trick?.isSuper ?? false) supers = round;
        },
      );
      expect(stats.streak, round + 1);
      expect(stats.pace, greaterThan(paceBefore));
    }
    expect(supers, 4); // The super trick happened on the 5th.
    expect(stats.score, greaterThan(5 * stats.pointsPerWord));
    await tester.pumpWidget(const SizedBox());
    flow.stop();
    await tester.pump(const Duration(seconds: 8));
  });

  testWidgets('each wipeout loses a life; the run ends when they run out', (
    tester,
  ) async {
    final stats = RunStats(startingLives: 2);
    final game = await _gameWithJumps(tester, stats: stats);
    final flow = game.wordFlow!;
    for (var lives = 2; lives > 0; lives--) {
      await _until(
        tester,
        game,
        () => game.jumps.stage == JumpStage.approaching,
      );
      final wrong = game.jumps.round!.options.firstWhere((o) => !o.isCorrect);
      final paceBefore = stats.pace;
      await _until(
        tester,
        game,
        () => game.jumps.stage == JumpStage.landed,
        eachFrame: () {
          if (game.jumps.canSteer) game.skier.lane = wrong.lane;
        },
      );
      expect(stats.lives, lives - 1);
      expect(stats.pace, lessThan(paceBefore));
    }
    expect(stats.ended, isFalse); // Not until the wipeout has played out.
    final jumps = flow.jumpCount;
    await _until(tester, game, () => stats.ended);
    expect(flow.jumpCount, jumps); // No new word.
    await tester.pump(const Duration(seconds: 12));
    expect(flow.jumpCount, jumps);
    expect(game.jumps.stage, JumpStage.none);
  });

  testWidgets("can't steer on the ramp or in the air", (tester) async {
    final game = await _gameWithJumps(tester);
    await _until(tester, game, () => game.jumps.stage == JumpStage.airborne);
    expect(game.jumps.canSteer, isFalse);
    expect(game.skier.inAir, isTrue);
  });
}
