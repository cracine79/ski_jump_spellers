import 'package:flame/game.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ski_jump_spellers/data/sample_words.dart';
import 'package:ski_jump_spellers/game/components/jump_ramp.dart';
import 'package:ski_jump_spellers/game/components/word_sign.dart';
import 'package:ski_jump_spellers/game/ski_game.dart';
import 'package:ski_jump_spellers/logic/word_flow.dart';
import 'package:ski_jump_spellers/logic/star_bank.dart';
import 'package:ski_jump_spellers/screens/game_screen.dart';
import 'package:ski_jump_spellers/screens/widgets/hud.dart';
import 'package:ski_jump_spellers/screens/widgets/jump_overlays.dart';

import 'fakes.dart';

/// A screen to try: its size, and the space kept clear at the top and
/// bottom (the notch, the status bar, the home bar), in logical pixels.
typedef _Screen = ({String name, Size size, double top, double bottom});

const List<_Screen> _screens = [
  (name: 'small phone', size: Size(320, 568), top: 20, bottom: 0),
  (name: 'iPhone SE', size: Size(375, 667), top: 20, bottom: 0),
  (name: 'iPhone', size: Size(393, 852), top: 59, bottom: 34),
  (name: 'big iPhone', size: Size(430, 932), top: 59, bottom: 34),
  (name: 'iPad mini', size: Size(744, 1133), top: 24, bottom: 20),
  (name: 'big iPad', size: Size(1024, 1366), top: 24, bottom: 20),
  (name: 'iPad sideways', size: Size(1366, 1024), top: 24, bottom: 20),
];

void main() {
  for (final screen in _screens) {
    testWidgets('the HUD stays clear of the game on a ${screen.name}', (
      tester,
    ) async {
      tester.view
        ..devicePixelRatio = 2
        ..physicalSize = screen.size * 2
        ..padding = FakeViewPadding(
          top: screen.top * 2,
          bottom: screen.bottom * 2,
        );
      addTearDown(tester.view.reset);

      final flow = WordFlow(
        speaker: FakeSpeaker(),
        sounds: FakeSounds(),
        words: sampleWords,
        bannerLead: Duration.zero,
        pauseBeforeSentence: Duration.zero,
      );
      addTearDown(flow.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: GameScreen(starBank: MemoryStarBank(), wordFlow: flow),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));

      final game = (tester.widget(
        find.byWidgetPredicate((w) => w is GameWidget),
      ) as GameWidget<SkiGame>).game!;

      // Everything the HUD puts on screen.
      Rect rectOf(Finder f) => tester.getRect(f);
      final hud = {
        'back button': rectOf(find.byTooltip('Back')),
        'score pill': rectOf(find.byType(ScorePill)),
        'progress bar': rectOf(find.byType(CourseProgressBar)),
        'face': rectOf(find.byType(ReactionPortrait)),
        'streak': rectOf(find.byType(StreakMeter)),
        'lives': rectOf(find.byType(LivesRow)),
      };

      // Everything on screen is inside the safe area, slightly in from the
      // edges.
      final safe = Rect.fromLTRB(
        0,
        screen.top,
        screen.size.width,
        screen.size.height - screen.bottom,
      );
      for (final MapEntry(:key, :value) in hud.entries) {
        expect(safe.deflate(4).contains(value.topLeft), isTrue, reason: key);
        expect(
          safe.deflate(4).contains(value.bottomRight),
          isTrue,
          reason: key,
        );
      }

      var sawSign = false, sawLetters = false;
      final problems = <String>{};
      void check(String what, Rect? rect) {
        if (rect == null) return;
        for (final MapEntry(:key, :value) in hud.entries) {
          if (value.overlaps(rect)) problems.add('$key covers $what');
        }
      }

      // Play about 20 seconds, steering to the far left and right lanes,
      // and check every few frames.
      for (var i = 0; i < 600; i++) {
        if (i % 90 == 0) {
          // Two steps, to go all the way across: far left, then far right.
          for (var step = 0; step < 2; step++) {
            (i ~/ 90).isEven ? game.skier.moveLeft() : game.skier.moveRight();
          }
        }
        await tester.pump(const Duration(milliseconds: 33));
        if (i % 3 != 0) continue;

        // The skier, lifted by any jump, on screen.
        final skier = game.skier;
        final box = skier.toRect().shift(Offset(0, -game.viewTop));
        check(
          'the skier',
          box.expandToInclude(box.shift(Offset(0, -skier.airHeight))),
        );
        // The replay button must not cover the skier either.
        final replay = find.byType(ReplayButton);
        if (replay.evaluate().isNotEmpty) {
          final r = tester.getRect(replay);
          if (r.overlaps(box)) problems.add('replay button covers the skier');
        }

        final sign = game.world.children.whereType<WordSign>().firstOrNull;
        if (sign?.drawnRect != null) sawSign = true;
        check('the word sign', sign?.drawnRect);

        for (final letters
            in game.world.descendants().whereType<JumpLetters>()) {
          if (letters.drawnRect != null) sawLetters = true;
          check('the letters "${letters.option.letters}"', letters.drawnRect);
        }
      }

      expect(sawSign, isTrue, reason: 'the word sign never showed');
      expect(sawLetters, isTrue, reason: 'the letters never showed');
      expect(problems, isEmpty);
    });
  }

  testWidgets(
    'the top row fits on the narrowest phone, even with big numbers',
    (tester) async {
      tester.view
        ..devicePixelRatio = 2
        ..physicalSize = const Size(320, 568) * 2;
      addTearDown(tester.view.reset);
      final flow = WordFlow(
        speaker: FakeSpeaker()..hold = true,
        sounds: FakeSounds(),
        words: sampleWords,
      );
      addTearDown(flow.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: GameScreen(starBank: MemoryStarBank(), wordFlow: flow),
        ),
      );
      final game = (tester.widget(
        find.byWidgetPredicate((w) => w is GameWidget),
      ) as GameWidget<SkiGame>).game!;
      for (var i = 0; i < 40; i++) {
        game.stats.recordCorrect();
      }
      game.stats
        ..earnSnowflakes(9999)
        ..snowflakesArrived(9999);
      await tester.pump(const Duration(milliseconds: 500));
      // (A row that doesn't fit would have thrown an overflow error.)
      final pill = tester.getRect(find.byType(ScorePill));
      expect(pill.right, lessThanOrEqualTo(320));
      flow.stop();
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 8));
    },
  );

  testWidgets('the word grows with the screen, iPads included', (tester) async {
    Future<double> signHeight(Size size) async {
      tester.view
        ..devicePixelRatio = 2
        ..physicalSize = size * 2;
      final flow = WordFlow(
        speaker: FakeSpeaker(),
        sounds: FakeSounds(),
        words: sampleWords,
        bannerLead: Duration.zero,
        pauseBeforeSentence: Duration.zero,
      );
      await tester.pumpWidget(
        MaterialApp(
          key: UniqueKey(),
          home: GameScreen(starBank: MemoryStarBank(), wordFlow: flow),
        ),
      );
      final game = (tester.widget(
        find.byWidgetPredicate((w) => w is GameWidget),
      ) as GameWidget<SkiGame>).game!;
      var tallest = 0.0;
      for (var i = 0; i < 300; i++) {
        await tester.pump(const Duration(milliseconds: 33));
        final sign = game.world.children.whereType<WordSign>().firstOrNull;
        final rect = sign?.drawnRect;
        if (rect != null && flow.phase == JumpPhase.showingWord) {
          tallest = rect.height > tallest ? rect.height : tallest;
        }
      }
      await tester.pumpWidget(const SizedBox());
      flow.dispose();
      return tallest;
    }

    addTearDown(tester.view.reset);
    final phone = await signHeight(const Size(393, 852));
    final iPad = await signHeight(const Size(820, 1180));
    expect(phone, greaterThan(0));
    // About twice as big, as the screen is about twice as wide (it used
    // to stop growing at phone-ish size).
    expect(iPad / phone, greaterThan(1.8));
  });
}
