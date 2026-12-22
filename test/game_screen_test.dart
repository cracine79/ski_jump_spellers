import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ski_jump_spellers/data/hype_lines.dart';
import 'package:ski_jump_spellers/data/sample_words.dart';
import 'package:ski_jump_spellers/logic/word_flow.dart';
import 'package:ski_jump_spellers/logic/star_bank.dart';
import 'package:ski_jump_spellers/screens/game_screen.dart';

import 'fakes.dart';

void main() {
  testWidgets('jump flow on the game screen', (tester) async {
    final speaker = FakeSpeaker()..hold = true;
    final sounds = FakeSounds();
    final flow = WordFlow(speaker: speaker, sounds: sounds, words: sampleWords);
    addTearDown(flow.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: GameScreen(starBank: MemoryStarBank(), wordFlow: flow),
      ),
    );

    Future<void> frames(int n) async {
      for (var i = 0; i < n; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
    }

    // About 1.5 seconds in, the first jump is announced.
    await frames(110);
    expect(flow.phase, isNot(JumpPhase.idle));
    expect(sounds.whooshes, 1);
    final banner = flow.banner!;
    expect(banner, isIn(hypeLines.map((l) => l.banner)));
    expect(find.text(banner), findsWidgets);

    // The voice says the hype line...
    await frames(60);
    expect(flow.phase, JumpPhase.speaking);
    expect(speaker.spoken.single, contains(flow.word!.word));

    // ...then the sentence...
    speaker.finishCurrent();
    await frames(30);
    expect(speaker.spoken.last, flow.word!.sentence);
    expect(flow.banner, isNull);

    // ...then the word shows and the replay button pops up.
    speaker.finishCurrent();
    await frames(30);
    expect(flow.phase, JumpPhase.showingWord);
    final replay = find.bySemanticsLabel('Hear the word again');
    expect(replay, findsOneWidget);

    // The sentence is only ever spoken, never shown.
    expect(find.textContaining(flow.word!.sentence), findsNothing);

    // Replay says the word and the sentence again.
    speaker
      ..hold = false
      ..spoken.clear();
    await tester.tap(replay);
    await frames(30);
    expect(speaker.spoken, [flow.word!.word, flow.word!.sentence]);

    // Leaving the screen stops the voice.
    final stopsBefore = speaker.stops;
    await tester.pumpWidget(const SizedBox());
    expect(speaker.stops, greaterThan(stopsBefore));
  });

  for (final (words, course) in [(8, 8), (3, 5)]) {
    testWidgets('a $words-word list on a 10-word course: $course words', (
      tester,
    ) async {
      final flow = WordFlow(
        speaker: FakeSpeaker()..hold = true,
        sounds: FakeSounds(),
        words: sampleWords.take(words).toList(),
      );
      addTearDown(flow.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: GameScreen(
            starBank: MemoryStarBank(),
            wordFlow: flow,
            courseLength: 10,
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 16));
      expect(find.bySemanticsLabel('0 of $course words done'), findsOneWidget);
    });
  }
}
