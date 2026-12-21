import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:material_ui/material_ui.dart';

import '../game/theme.dart';
import '../logic/app_settings.dart';
import '../services/voice_speaker.dart';
import 'privacy_screen.dart';
import 'voice_screen.dart';
import 'word_lists_screen.dart' show showParentGate;
import 'widgets/storybook.dart';

/// The player's settings: sound effects and music on or off, the reading
/// voice, words per course, and the privacy policy (for grown-ups).
/// Changes are saved on the device straight away (see [AppSettings]).
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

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
                  'SETTINGS',
                  fill: Palette.snowHighlight,
                  fontSize: 46,
                ),
              ),
              const SizedBox(height: 20),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  children: [
                    _Card(
                      icon: Icons.volume_up_rounded,
                      title: 'Sound effects',
                      subtitle: 'The voice reading the words always stays on.',
                      trailing: ValueListenableBuilder<bool>(
                        valueListenable: AppSettings.soundOn,
                        builder: (context, on, _) => Switch(
                          value: on,
                          activeThumbColor: Palette.snowHighlight,
                          activeTrackColor: Palette.pine,
                          onChanged: AppSettings.setSoundOn,
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    _Card(
                      icon: Icons.music_note_rounded,
                      title: 'Music',
                      subtitle: 'Cheerful music in the background.',
                      trailing: ValueListenableBuilder<bool>(
                        valueListenable: AppSettings.musicOn,
                        builder: (context, on, _) => Switch(
                          value: on,
                          activeThumbColor: Palette.snowHighlight,
                          activeTrackColor: Palette.pine,
                          onChanged: AppSettings.setMusicOn,
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    // Shows the voice in use; tap to pick another.
                    ValueListenableBuilder<String>(
                      valueListenable: AppSettings.voiceId,
                      builder: (context, _, _) => FutureBuilder<String?>(
                        future: VoiceSpeaker.nameInUse(),
                        builder: (context, snap) => _Card(
                          icon: Icons.record_voice_over_rounded,
                          title: 'Voice',
                          subtitle: snap.data == null
                              ? 'Who reads the words. Tap to pick.'
                              : '${snap.data!} reads the words. '
                                    'Tap to pick.',
                          trailing: const Padding(
                            padding: EdgeInsets.only(right: 8),
                            child: Icon(
                              Icons.chevron_right_rounded,
                              color: Palette.ink,
                              size: 34,
                            ),
                          ),
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => const VoiceScreen(),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    _Card(
                      icon: Icons.flag_rounded,
                      title: 'Words per course',
                      subtitle: 'How many words before the finish line.',
                      trailing: ValueListenableBuilder<int>(
                        valueListenable: AppSettings.wordsPerCourse,
                        builder: (context, words, _) => Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: 'Fewer words',
                              icon: const Icon(Icons.remove_circle_rounded),
                              color: Palette.skyDeep,
                              iconSize: 34,
                              onPressed: words > AppSettings.minWords
                                  ? () =>
                                        AppSettings.setWordsPerCourse(words - 1)
                                  : null,
                            ),
                            SizedBox(
                              width: 36,
                              child: Text(
                                '$words',
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontSize: 26,
                                  fontWeight: FontWeight.w900,
                                  color: Palette.ink,
                                ),
                              ),
                            ),
                            IconButton(
                              tooltip: 'More words',
                              icon: const Icon(Icons.add_circle_rounded),
                              color: Palette.skyDeep,
                              iconSize: 34,
                              onPressed: words < AppSettings.maxWords
                                  ? () =>
                                        AppSettings.setWordsPerCourse(words + 1)
                                  : null,
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    // For grown-ups: behind the grown-up question.
                    _Card(
                      icon: Icons.shield_rounded,
                      title: 'Privacy Policy',
                      subtitle: 'For grown-ups.',
                      trailing: const Padding(
                        padding: EdgeInsets.only(right: 8),
                        child: Icon(
                          Icons.chevron_right_rounded,
                          color: Palette.ink,
                          size: 34,
                        ),
                      ),
                      onTap: () async {
                        final navigator = Navigator.of(context);
                        if (!await showParentGate(
                          context,
                          task: 'read the privacy policy',
                        )) {
                          return;
                        }
                        await navigator.push(
                          MaterialPageRoute<void>(
                            builder: (_) => const PrivacyScreen(),
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 18),
                    // A thank-you to the music's author (not required).
                    const Text(
                      musicCredit,
                      key: Key('musicCredit'),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Palette.ink,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    // Only when running from your computer.
                    if (kDebugMode) ...[
                      const SizedBox(height: 14),
                      _Card(
                        icon: Icons.bug_report_rounded,
                        title: 'Debug mode',
                        subtitle:
                            'Shows the debug panel button on the '
                            'start screen.',
                        trailing: ValueListenableBuilder<bool>(
                          valueListenable: AppSettings.debugMode,
                          builder: (context, on, _) => Switch(
                            value: on,
                            activeThumbColor: Palette.snowHighlight,
                            activeTrackColor: Palette.pine,
                            onChanged: AppSettings.setDebugMode,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Thanks the author of the background music, which is free to use (CC0).
const musicCredit = 'Music: Flowerbed Fields by Zane Little Music';

/// One setting on a white rounded card.
class _Card extends StatelessWidget {
  const _Card({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.trailing,
    this.onTap,
  });

  final IconData icon;
  final String title, subtitle;
  final Widget trailing;

  /// Makes the whole card a button.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final card = Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
      decoration: BoxDecoration(
        color: Palette.snowHighlight,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Palette.ink, width: 3),
      ),
      child: Row(
        children: [
          Icon(icon, color: Palette.skyDeep, size: 32),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w900,
                    color: Palette.ink,
                  ),
                ),
                Text(
                  subtitle,
                  style: const TextStyle(fontSize: 14, color: Palette.inkSoft),
                ),
              ],
            ),
          ),
          trailing,
        ],
      ),
    );
    if (onTap == null) return card;
    return Semantics(
      button: true,
      label: '$title. $subtitle',
      excludeSemantics: true,
      child: GestureDetector(onTap: onTap, child: card),
    );
  }
}
