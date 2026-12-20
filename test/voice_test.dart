import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ski_jump_spellers/logic/app_settings.dart';
import 'package:ski_jump_spellers/screens/settings_screen.dart';
import 'package:ski_jump_spellers/screens/voice_screen.dart';
import 'package:ski_jump_spellers/services/speech.dart';
import 'package:ski_jump_spellers/services/voice_clips.dart';
import 'package:ski_jump_spellers/services/voices.dart';

import 'fakes.dart';

const _device = [
  VoiceOption(id: 'samantha', name: 'Samantha', locale: 'en-US'),
  VoiceOption(id: 'daniel', name: 'Daniel', locale: 'en-GB'),
  VoiceOption(id: 'ava', name: 'Ava', locale: 'en-US', quality: 'premium'),
  VoiceOption(id: 'zoe', name: 'Zoe', locale: 'en-US', quality: 'enhanced'),
  VoiceOption(id: 'thomas', name: 'Thomas', locale: 'fr-FR'),
  VoiceOption(
    id: 'com.apple.speech.synthesis.voice.Bells',
    name: 'Bells',
    locale: 'en-US',
  ),
  VoiceOption(
    id: 'com.apple.eloquence.en-US.Rocko',
    name: 'Rocko',
    locale: 'en-US',
  ),
];

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    Voices.loader = () async => _device;
    Voices.refresh();
    // No recorded voices, unless a test gives some.
    VoiceClips.loader = (_) async => VoiceClips.none;
    VoiceClips.reset();
    await AppSettings.setVoice('');
  });

  test('offers English voices, nicest first, without silly ones', () async {
    final names = [for (final v in await Voices.english()) v.name];
    expect(names, ['Ava', 'Zoe', 'Samantha', 'Daniel']);
  });

  test('uses the nicest voice until one is picked', () async {
    expect((await Voices.chosen())!.name, 'Ava');
    await AppSettings.setVoice('daniel');
    expect((await Voices.chosen())!.name, 'Daniel');
    // A picked voice that's gone from the device: back to the nicest.
    await AppSettings.setVoice('gone');
    expect((await Voices.chosen())!.name, 'Ava');
  });

  test('no voices to list: the device default is used', () async {
    Voices.loader = () async => throw Exception('no plugin');
    Voices.refresh();
    expect(await Voices.chosen(), isNull);
  });

  testWidgets('tapping a voice picks it and says a sample', (tester) async {
    final speaker = FakeSpeaker();
    await tester.pumpWidget(MaterialApp(home: VoiceScreen(speaker: speaker)));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Ava, picked'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Pick Daniel'));
    await tester.pumpAndSettle();
    expect(AppSettings.voiceId.value, 'daniel');
    expect(speaker.spoken, [VoiceScreen.sample]);
    expect(find.bySemanticsLabel('Daniel, picked'), findsOneWidget);
  });

  testWidgets('Settings shows the voice and opens the picker', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: SettingsScreen()));
    await tester.pumpAndSettle();
    expect(find.textContaining('Ava reads the words'), findsOneWidget);
    await tester.tap(find.textContaining('Ava reads the words'));
    await tester.pumpAndSettle();
    expect(find.byType(VoiceScreen), findsOneWidget);
  });

  group('the spelling word is said on its own, slower and louder', () {
    test('in a hype line', () {
      expect(SpeechPart.split('Gnarly jump coming up! Spell bird!', 'bird'), [
        const SpeechPart('Gnarly jump coming up! Spell'),
        const SpeechPart('bird!', emphasized: true),
      ]);
    });

    test('in a sentence, with any capitals or an ending', () {
      expect(SpeechPart.split('Birds sing in the tree.', 'bird'), [
        const SpeechPart('Birds', emphasized: true),
        const SpeechPart('sing in the tree.'),
      ]);
      expect(SpeechPart.split('We jumped on Thursday morning.', 'Thursday'), [
        const SpeechPart('We jumped on'),
        const SpeechPart('Thursday', emphasized: true),
        const SpeechPart('morning.'),
      ]);
    });

    test('only as a whole word', () {
      expect(SpeechPart.split('A birdhouse in the snow.', 'bird'), [
        const SpeechPart('A birdhouse in the snow.'),
      ]);
    });

    test('the word alone, or no word given', () {
      expect(SpeechPart.split('whirl', 'whirl'), [
        const SpeechPart('whirl', emphasized: true),
      ]);
      expect(SpeechPart.split('Hello there.', null), [
        const SpeechPart('Hello there.'),
      ]);
    });
  });
}
