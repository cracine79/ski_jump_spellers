import 'package:material_ui/material_ui.dart';

import '../game/theme.dart';
import '../logic/app_settings.dart';
import '../services/speech.dart';
import '../services/voice_clips.dart';
import '../services/voice_speaker.dart';
import '../services/voices.dart';
import 'widgets/storybook.dart';

/// Pick the voice that reads the words: one of the recorded voices (the
/// nicest, listed first) or one of the phone's own. Tapping a voice picks
/// it and says a sample line, so you can hear it straight away.
class VoiceScreen extends StatefulWidget {
  const VoiceScreen({super.key, this.speaker});

  /// Says the sample line. The real voice unless a test passes a fake.
  final Speaker? speaker;

  /// What a voice says when it's tapped.
  static const String sample = 'Gnarly jump coming up! Spell bird!';

  @override
  State<VoiceScreen> createState() => _VoiceScreenState();
}

class _VoiceScreenState extends State<VoiceScreen> {
  late final Speaker _speaker = widget.speaker ?? VoiceSpeaker();
  late final Future<List<VoiceOption>> _voices;
  late final Future<List<RecordedVoice>> _recorded;

  @override
  void initState() {
    super.initState();
    Voices.refresh(); // Find voices downloaded since last time.
    _voices = Voices.english();
    _recorded = _recordedVoices();
  }

  /// The recorded voices that have clips.
  static Future<List<RecordedVoice>> _recordedVoices() async => [
    for (final v in RecordedVoice.all)
      if (!(await VoiceClips.load(v)).isEmpty) v,
  ];

  @override
  void dispose() {
    // Never let a voice error get in the way of leaving the screen.
    _speaker.stop().catchError((Object _) {});
    super.dispose();
  }

  Future<void> _pick(String id) async {
    await AppSettings.setVoice(id);
    await _speaker.stop();
    await _speaker.speak(VoiceScreen.sample, emphasize: 'bird');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Palette.sky, Palette.skyLight, Palette.sunsetLilac],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: IconButton(
                    iconSize: 28,
                    style: IconButton.styleFrom(
                      backgroundColor: Palette.snowHighlight,
                      foregroundColor: Palette.ink,
                      side: const BorderSide(color: Palette.ink, width: 3),
                    ),
                    icon: const Icon(Icons.arrow_back_rounded),
                    tooltip: 'Back',
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ),
              ),
              const FittedBox(
                child: OutlinedTitle(
                  'VOICE',
                  fill: Palette.snowHighlight,
                  fontSize: 46,
                ),
              ),
              const SizedBox(height: 8),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 24),
                child: Text(
                  'Tap a voice to hear it and pick it!',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: Palette.ink,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Expanded(
                child: FutureBuilder<(List<RecordedVoice>, List<VoiceOption>)>(
                  future: (_recorded, _voices).wait,
                  builder: (context, snap) {
                    if (!snap.hasData) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    final (recorded, voices) = snap.data!;
                    return ValueListenableBuilder<String>(
                      valueListenable: AppSettings.voiceId,
                      builder: (context, id, _) {
                        // The one in use: the saved pick, else the first
                        // recorded voice, else the nicest phone voice.
                        final recordedPick = RecordedVoice.forSetting(id);
                        final String? inUse;
                        if (recordedPick != null &&
                            recorded.contains(recordedPick)) {
                          inUse = recordedPick.settingId;
                        } else if (voices.any((v) => v.id == id)) {
                          inUse = id;
                        } else if (recorded.isNotEmpty) {
                          inUse = recorded.first.settingId;
                        } else {
                          inUse = voices.firstOrNull?.id;
                        }
                        return ListView(
                          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                          children: [
                            for (final v in recorded) ...[
                              _VoiceCard(
                                name: v.name,
                                details: v.about,
                                chosen: v.settingId == inUse,
                                onTap: () => _pick(v.settingId),
                              ),
                              const SizedBox(height: 10),
                            ],
                            if (recorded.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              const _Heading('Phone voices'),
                              const SizedBox(height: 8),
                            ],
                            if (voices.isEmpty)
                              const _Note(
                                'No voices found. The phone\'s usual voice '
                                'will read the words.',
                              ),
                            for (final v in voices) ...[
                              _VoiceCard(
                                name: v.name,
                                details: v.qualityLabel == null
                                    ? v.accent
                                    : '${v.accent} · ${v.qualityLabel}',
                                chosen: v.id == inUse,
                                onTap: () => _pick(v.id),
                              ),
                              const SizedBox(height: 10),
                            ],
                            const SizedBox(height: 6),
                            const _Note(
                              'Want a more natural voice? On the iPhone, '
                              'open Settings > Accessibility > Spoken '
                              'Content > Voices > English. Download a voice '
                              'marked Enhanced or Premium (Ava, Zoe and Evan '
                              'are lovely), then come back and pick it here.',
                            ),
                          ],
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One voice: its name and a line about it. Yellow with a check when it's
/// the one in use.
class _VoiceCard extends StatelessWidget {
  const _VoiceCard({
    required this.name,
    required this.details,
    required this.chosen,
    required this.onTap,
  });

  final String name;
  final String details;
  final bool chosen;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: chosen,
      label: chosen ? '$name, picked' : 'Pick $name',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
          decoration: BoxDecoration(
            color: chosen ? Palette.yellow : Palette.snowHighlight,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: Palette.ink, width: chosen ? 5 : 3),
          ),
          child: Row(
            children: [
              const Icon(
                Icons.record_voice_over_rounded,
                color: Palette.skyDeep,
                size: 30,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w900,
                        color: Palette.ink,
                      ),
                    ),
                    Text(
                      details,
                      style: const TextStyle(
                        fontSize: 14,
                        color: Palette.inkSoft,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                chosen ? Icons.check_circle_rounded : Icons.play_circle_rounded,
                color: chosen ? Palette.pine : Palette.skyDeep,
                size: 34,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A small heading between groups of voices.
class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(
        fontSize: 18,
        fontWeight: FontWeight.w900,
        color: Palette.ink,
      ),
    );
  }
}

/// A short note on a soft white card.
class _Note extends StatelessWidget {
  const _Note(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Palette.snowHighlight.withValues(alpha: 0.8),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Text(
        text,
        style: const TextStyle(fontSize: 15, color: Palette.ink),
      ),
    );
  }
}
