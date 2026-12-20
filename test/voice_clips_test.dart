import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ski_jump_spellers/logic/app_settings.dart';
import 'package:ski_jump_spellers/screens/voice_screen.dart';
import 'package:ski_jump_spellers/services/voice_clips.dart';
import 'package:ski_jump_spellers/services/voice_speaker.dart';
import 'package:ski_jump_spellers/services/voices.dart';

import 'fakes.dart';

const _clips = VoiceClips(
  hype: {'Gnarly jump coming up! Spell {word}!': 'h_gnarly.m4a'},
  words: {'whale': 'w_whale.m4a', 'bird': 'w_bird.m4a'},
  lines: {'Two whales swam past our boat.': 's_whales.m4a'},
);

void main() {
  group('which clips say a line', () {
    test('a hype line: the line up to the word, then the word', () {
      expect(
        _clips.clipsFor(
          'Gnarly jump coming up! Spell whale!',
          emphasize: 'whale',
        ),
        ['h_gnarly.m4a', 'w_whale.m4a'],
      );
    });

    test('a sentence, and a word on its own', () {
      expect(
        _clips.clipsFor('Two whales swam past our boat.', emphasize: 'whale'),
        ['s_whales.m4a'],
      );
      expect(_clips.clipsFor('whale', emphasize: 'whale'), ['w_whale.m4a']);
      expect(_clips.clipsFor('Whale!'), ['w_whale.m4a']);
    });

    test('nothing recorded: the phone voice says the whole line', () {
      // A typed-in word with no clip, even in a recorded hype line.
      expect(
        _clips.clipsFor(
          'Gnarly jump coming up! Spell moose!',
          emphasize: 'moose',
        ),
        isNull,
      );
      expect(
        _clips.clipsFor('A moose ate my mitten.', emphasize: 'moose'),
        isNull,
      );
      // A hype line that wasn't recorded.
      expect(
        _clips.clipsFor('Big air ahead! Spell whale!', emphasize: 'whale'),
        isNull,
      );
    });

    test('reads a manifest', () {
      final clips = VoiceClips.fromJson({
        'hype': {'Here we go! Spell {word}!': 'h.m4a'},
        'words': {'bird': 'w.m4a'},
        'lines': <String, String>{},
        'check': <String>[],
      });
      expect(clips.clipsFor('Here we go! Spell bird!', emphasize: 'bird'), [
        'h.m4a',
        'w.m4a',
      ]);
      expect(VoiceClips.none.isEmpty, isTrue);
    });
  });

  group('picking a recorded voice', () {
    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      Voices.loader = () async => const [
        VoiceOption(
          id: 'ava',
          name: 'Ava',
          locale: 'en-US',
          quality: 'premium',
        ),
      ];
      Voices.refresh();
      // Aoede is recorded, Rasalgethi isn't yet.
      VoiceClips.loader = (v) async =>
          v.id == 'aoede' ? _clips : VoiceClips.none;
      VoiceClips.reset();
      await AppSettings.setVoice('');
    });

    test('the first recorded voice is used until another is picked', () async {
      expect(await VoiceSpeaker.nameInUse(), 'Aoede');
      expect(
        await VoiceSpeaker.plan(
          'Gnarly jump coming up! Spell bird!',
          emphasize: 'bird',
        ),
        ['aoede/h_gnarly.m4a', 'aoede/w_bird.m4a'],
      );
      await AppSettings.setVoice('ava');
      expect(await VoiceSpeaker.nameInUse(), 'Ava');
      expect(await VoiceSpeaker.plan('Whale!'), isNull);
      // Picked but not recorded: the phone's voice.
      await AppSettings.setVoice('recorded:rasalgethi');
      expect(await VoiceSpeaker.plan('Whale!'), isNull);
    });

    testWidgets('the voice screen lists recorded voices first', (tester) async {
      final speaker = FakeSpeaker();
      await tester.pumpWidget(MaterialApp(home: VoiceScreen(speaker: speaker)));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Aoede, picked'), findsOneWidget);
      expect(find.text('Rasalgethi'), findsNothing); // Not recorded yet.
      expect(find.text('Phone voices'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Pick Ava'));
      await tester.pumpAndSettle();
      expect(AppSettings.voiceId.value, 'ava');
      await tester.tap(find.bySemanticsLabel('Pick Aoede'));
      await tester.pumpAndSettle();
      expect(AppSettings.voiceId.value, 'recorded:aoede');
      expect(speaker.spoken, [VoiceScreen.sample, VoiceScreen.sample]);
    });
  });
}
