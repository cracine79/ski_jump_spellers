import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';

/// Something that can say things out loud.
///
/// The game only talks to this interface, so tests can swap in a fake
/// that just records what would have been said.
abstract interface class Speaker {
  /// Says [text] and completes when it has finished speaking.
  Future<void> speak(String text);

  /// Stops speaking straight away.
  Future<void> stop();
}

/// The real voice, using the device's built-in text-to-speech.
class TtsSpeaker implements Speaker {
  /// 0.5 is normal speed on both iOS and Android, so this is a little
  /// slower: clear for children, without sounding robotic.
  static const double speechRate = 0.42;

  final FlutterTts _tts = FlutterTts();
  late final Future<void> _ready = _setUp();

  Future<void> _setUp() async {
    // Make speak() wait until the speech is finished.
    await _tts.awaitSpeakCompletion(true);
    await _tts.setLanguage('en-US');
    await _tts.setSpeechRate(speechRate);
    await _tts.setPitch(1.05); // A touch brighter and friendlier.
    await _tts.setVolume(1.0);
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      // Play even with the silent switch on, and mix with sound effects
      // instead of stopping them.
      await _tts.setSharedInstance(true);
      await _tts.setIosAudioCategory(IosTextToSpeechAudioCategory.playback, [
        IosTextToSpeechAudioCategoryOptions.mixWithOthers,
      ]);
    }
  }

  @override
  Future<void> speak(String text) async {
    await _ready;
    await _tts.speak(text);
  }

  @override
  Future<void> stop() async {
    await _ready;
    await _tts.stop();
  }
}
