import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flame/game.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ski_jump_spellers/data/characters.dart';
import 'package:ski_jump_spellers/game/components/skier.dart';
import 'package:ski_jump_spellers/game/ski_game.dart';
import 'package:ski_jump_spellers/game/skier_moves.dart';
import 'package:ski_jump_spellers/game/skier_sheet.dart';
import 'package:ski_jump_spellers/logic/reaction.dart';

Future<SkiGame> _game(WidgetTester tester) async {
  final game = SkiGame();
  await tester.pumpWidget(MaterialApp(home: GameWidget(game: game)));
  await _frames(tester, 3);
  return game;
}

/// Runs [n] frames, returning the skier's frame names, in order, without
/// repeats in a row.
Future<List<String>> _frames(
  WidgetTester tester,
  int n, {
  SkiGame? game,
}) async {
  final seen = <String>[];
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(microseconds: 16667));
    final frame = game?.skier.currentFrame;
    if (frame != null && (seen.isEmpty || seen.last != frame)) seen.add(frame);
  }
  return seen;
}

void main() {
  test('every animation names real frames, with a time for each', () {
    final sheet = SkierSheet.loaded!;
    final moves = [
      SkierMoves.glide,
      SkierMoves.turnLeft,
      SkierMoves.turnRight,
      SkierMoves.landing,
      SkierMoves.fistPump,
      SkierMoves.stumble,
      SkierMoves.wipeout,
      SkierMoves.flail,
      SkierMoves.finishStop,
    ];
    for (final move in moves) {
      expect(move.frames.length, move.stepTimes.length);
      for (final name in move.frames) {
        expect(sheet.frames, contains(name));
      }
    }
    for (final name in SkierMoves.crouch) {
      expect(sheet.frames, contains(name));
    }
    expect(SkierMoves.wipeout.frames, hasLength(6)); // The wipeout strip.
  });

  test('tricks by streak, each fitted to the time in the air', () {
    final sheet = SkierSheet.loaded!;
    final random = Random(3);
    for (var streak = 1; streak <= 8; streak++) {
      for (var i = 0; i < 20; i++) {
        final trick = Trick.forStreak(streak, random);
        for (final (name, _) in trick.keys) {
          expect(sheet.frames, contains(name));
        }
        final frames = trick.keys.map((k) => k.$1).join(' ');
        if (streak <= 2) {
          expect(frames, isNot(contains('spin360')));
          expect(frames, isNot(contains('backflip')));
          // A grab holds frame 3 for most of the time.
          final hold = trick.keys.firstWhere((k) => k.$1.endsWith('_3'));
          expect(hold.$2, greaterThan(0.5));
        } else if (streak <= 4) {
          expect(frames, contains('spin360'));
          expect(trick.isSuper, isFalse);
        } else {
          expect(trick.isSuper, isTrue);
          expect(['BACKFLIP!', '720!'], contains(trick.name));
          if (trick.name == '720!') {
            expect(trick.keys, hasLength(16)); // Two spins.
          }
        }
        // However long the air time, the trick fills it exactly.
        for (final seconds in [0.4, 0.65, 1.3]) {
          expect(trick.fitTo(seconds).duration, closeTo(seconds, 1e-9));
        }
      }
    }
  });

  test('every character has an everyday and a super trick on its sheet', () {
    for (final c in characters.where((c) => c.hasArt)) {
      expect(c.tricks.where((t) => !t.isSuper), isNotEmpty, reason: c.name);
      expect(c.tricks.where((t) => t.isSuper), isNotEmpty, reason: c.name);
      final json = jsonDecode(
        File('${c.artFolder}skier_sheet.json').readAsStringSync(),
      ) as Map<String, dynamic>;
      final frames = json['frames'] as Map<String, dynamic>;
      for (final t in c.tricks) {
        for (final name in t.frameNames) {
          expect(frames, contains(name), reason: '${c.name}: $name');
        }
        final trick = t.trick;
        expect(trick.isSuper, t.isSuper);
        expect(trick.keys, hasLength(t.count * t.repeat));
        expect(trick.fitTo(0.8).duration, closeTo(0.8, 1e-9));
      }
    }
  });

  test("a character's own tricks come up, at the right streaks", () {
    final yeti = characters.firstWhere((c) => c.id == 'yeti');
    final random = Random(7);
    final everyday = <String>{};
    final supers = <String>{};
    for (var i = 0; i < 400; i++) {
      everyday.add(Trick.forStreak(1, random, signature: yeti.tricks).name);
      supers.add(Trick.forStreak(6, random, signature: yeti.tricks).name);
      final middle = Trick.forStreak(3, random, signature: yeti.tricks);
      expect(middle.keys.first.$1, startsWith('spin360'));
    }
    expect(everyday, contains('FLUFF PUFF!'));
    expect(everyday, isNot(contains('YETI TORNADO!')));
    expect(everyday, contains('TAIL GRAB!'));
    expect(
      supers,
      containsAll(['YETI TORNADO!', 'DOUBLE BACKFLIP!', 'BACKFLIP!', '720!']),
    );
    expect(supers, isNot(contains('FLUFF PUFF!')));
  });

  testWidgets('gliding loops through glide_cycle, slowly', (tester) async {
    final game = await _game(tester);
    final seen = await _frames(tester, 60 * 2, game: game); // 2 seconds.
    expect(seen.toSet(), {'glide_cycle_1', 'glide_cycle_2', 'glide_cycle_3'});
    // ~0.25 s a frame: about 8 changes in 2 seconds.
    expect(seen.length, inInclusiveRange(7, 10));
    // Left, centre, right, centre: every other frame is the centre one,
    // so it never jumps straight from leaning left to leaning right.
    for (var i = 1; i < seen.length; i++) {
      final pair = {seen[i - 1], seen[i]};
      expect(
        pair,
        contains('glide_cycle_2'),
        reason: 'went ${seen[i - 1]} → ${seen[i]}',
      );
    }
  });

  testWidgets('a lane change shows a turn, then glides again', (tester) async {
    final game = await _game(tester);
    game.skier.moveLeft();
    await _frames(tester, 3);
    expect(game.skier.pose, SkierPose.turn);
    expect(game.skier.currentFrame, 'turn_left_1');
    await _frames(tester, 60);
    expect(game.skier.pose, SkierPose.glide);

    game.skier.moveRight();
    await _frames(tester, 3);
    expect(game.skier.currentFrame, 'turn_right_1');
  });

  testWidgets('a clean landing: landing, fist pump, then gliding', (
    tester,
  ) async {
    final game = await _game(tester);
    game.skier.land();
    final seconds = SkierMoves.landing.duration + SkierMoves.fistPump.duration;
    final seen = await _frames(tester, (seconds * 60).round() + 10, game: game);
    expect(seen.take(6), [
      ...SkierMoves.landing.frames,
      ...SkierMoves.fistPump.frames,
    ]);
    expect(game.skier.pose, SkierPose.glide);
  });

  testWidgets('a wipeout plays the wipeout strip, then gets back up', (
    tester,
  ) async {
    final game = await _game(tester);
    game.skier.wipeOut();
    expect(game.skier.isWipingOut, isTrue);
    final frames = (SkierMoves.wipeout.duration * 60).round();
    final seen = await _frames(tester, frames - 3, game: game);
    expect(seen, SkierMoves.wipeout.frames);
    expect(game.skier.isWipingOut, isTrue);
    await _frames(tester, 10);
    expect(game.skier.isWipingOut, isFalse);
    expect(game.skier.pose, SkierPose.glide);
  });

  testWidgets('a stumble wobbles, then glides', (tester) async {
    final game = await _game(tester);
    game.skier.stumble();
    final seen = await _frames(tester, 50, game: game);
    expect(seen.take(4), SkierMoves.stumble.frames);
    expect(game.skier.pose, SkierPose.glide);
  });

  testWidgets('the finish skids to a stop and holds the last frame', (
    tester,
  ) async {
    final game = await _game(tester);
    game.skier.celebrate();
    final seen = await _frames(tester, 120, game: game);
    expect(seen, SkierMoves.finishStop.frames);
    expect(game.skier.currentFrame, 'finish_stop_4');
    expect(game.skier.isCelebrating, isTrue);
  });

  test('the face: background, flashes, and holding for good', () {
    final reaction = Reaction();
    var changes = 0;
    reaction.addListener(() => changes++);
    expect(reaction.mood, Mood.neutral);
    reaction.background = Mood.nervous;
    expect(reaction.mood, Mood.nervous);
    reaction.flash(Mood.excited, seconds: 1);
    expect(reaction.mood, Mood.excited);
    reaction.update(0.6);
    expect(reaction.mood, Mood.excited);
    reaction.update(0.6);
    expect(reaction.mood, Mood.nervous); // Back to the background.
    reaction.hold(Mood.celebrating);
    reaction.flash(Mood.dizzy);
    expect(reaction.mood, Mood.celebrating); // Held wins.
    expect(changes, 4);
    expect(Mood.values.map((m) => m.portrait), [1, 2, 3, 4, 5]);
  });

  test('the bonus jump offers 3 tricks, own super tricks first', () {
    for (final c in characters) {
      final choices = Trick.bonusChoices(signature: c.tricks);
      expect(choices, hasLength(3), reason: c.name);
      expect(choices.every((t) => t.isSuper), isTrue, reason: c.name);
      expect(choices.map((t) => t.name).toSet(), hasLength(3), reason: c.name);
      final own = c.tricks.where((t) => t.isSuper).first.trick;
      // Their super trick, done twice.
      expect(choices.first.name, 'DOUBLE ${own.name}', reason: c.name);
      expect(choices.first.keys, hasLength(own.keys.length * 2));
      // Each has a picture on the character's sheet.
      final json = jsonDecode(
        File('${c.artFolder}skier_sheet.json').readAsStringSync(),
      ) as Map<String, dynamic>;
      final frames = json['frames'] as Map<String, dynamic>;
      for (final t in choices) {
        expect(frames, contains(t.pictureFrame), reason: '${c.name} ${t.name}');
      }
    }
    final yeti = characters.firstWhere((c) => c.id == 'yeti');
    expect(Trick.bonusChoices(signature: yeti.tricks).map((t) => t.name), [
      'DOUBLE YETI TORNADO!',
      'FREEBIRD!',
      'SNOWBALL RIDER!',
    ]);
    // Without bonus tricks: other super tricks, then a backflip and 720.
    final noBonus = yeti.tricks.where((t) => !t.isBonus).toList();
    expect(Trick.bonusChoices(signature: noBonus).map((t) => t.name), [
      'DOUBLE YETI TORNADO!',
      'DOUBLE BACKFLIP!',
      'BACKFLIP!',
    ]);
  });

  test('bonus tricks: picked on the bonus jump, never by the streak', () {
    for (final c in characters) {
      final bonus = [
        for (final t in c.tricks)
          if (t.isBonus) t.trick.name,
      ];
      expect(bonus, hasLength(2), reason: c.name);
      final superTrick = c.tricks.firstWhere((t) => t.isSuper && !t.isBonus);
      expect(Trick.bonusChoices(signature: c.tricks).map((t) => t.name), [
        'DOUBLE ${superTrick.name}',
        ...bonus,
      ], reason: c.name);
      final random = Random(3);
      for (var i = 0; i < 300; i++) {
        for (final streak in [1, 3, 6]) {
          final t = Trick.forStreak(streak, random, signature: c.tricks);
          expect(bonus, isNot(contains(t.name)), reason: c.name);
        }
      }
    }
    final ruby = characters.firstWhere((c) => c.id == 'ruby');
    final unicorn = Trick.bonusChoices(signature: ruby.tricks)
        .firstWhere((t) => t.name == 'UNICORN RUBY!');
    expect(unicorn.pictureFrame, 'unicorn_roll_6');
  });
}
