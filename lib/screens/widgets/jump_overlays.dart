import 'dart:math';

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:material_ui/material_ui.dart';

import '../../game/game_settings.dart';
import '../../game/skier_moves.dart';
import '../../game/skier_sheet.dart';
import '../../game/theme.dart';
import '../../logic/word_flow.dart';
import 'storybook.dart';

/// The "GNARLY JUMP AHEAD!" banner. Slides in from the side while the
/// [WordFlow] has a [WordFlow.banner], and slides away when it's cleared.
class JumpBanner extends StatefulWidget {
  const JumpBanner({super.key, required this.flow});

  final WordFlow flow;

  @override
  State<JumpBanner> createState() => _JumpBannerState();
}

class _JumpBannerState extends State<JumpBanner> {
  // Remember the last text so it stays visible while sliding away.
  String _text = '';

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.flow,
      builder: (context, _) {
        final banner = widget.flow.banner;
        final visible = banner != null;
        if (banner != null) _text = banner;

        return AnimatedSlide(
          offset: visible ? Offset.zero : const Offset(-1.6, 0),
          duration: const Duration(milliseconds: 450),
          curve: visible ? Curves.easeOutBack : Curves.easeInCubic,
          child: AnimatedOpacity(
            opacity: visible ? 1 : 0,
            duration: const Duration(milliseconds: 300),
            child: Transform.rotate(
              angle: -0.04,
              child: Container(
                constraints: BoxConstraints(
                  maxWidth: MediaQuery.sizeOf(context).width * 0.9,
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 22,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: Palette.red,
                  borderRadius: BorderRadius.circular(40),
                  border: Border.all(color: Palette.ink, width: 4),
                  boxShadow: const [
                    BoxShadow(color: Palette.ink, offset: Offset(0, 6)),
                  ],
                ),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: OutlinedTitle(
                    _text,
                    fill: Palette.yellow,
                    fontSize: 32,
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// The big round speaker button. Pops up once the word is showing and
/// asks the [WordFlow] to say the word and sentence again.
class ReplayButton extends StatelessWidget {
  const ReplayButton({super.key, required this.flow});

  final WordFlow flow;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: flow,
      builder: (context, _) {
        final visible = flow.phase == JumpPhase.showingWord;
        return IgnorePointer(
          ignoring: !visible,
          child: AnimatedScale(
            scale: visible ? 1 : 0,
            duration: const Duration(milliseconds: 350),
            curve: visible ? Curves.easeOutBack : Curves.easeIn,
            child: RoundChunkyButton(
              icon: Icons.volume_up_rounded,
              label: 'Hear the word again',
              onPressed: flow.replay,
            ),
          ),
        );
      },
    );
  }
}

/// On the bonus jump: "PICK A TRICK!" and a big button for each trick
/// (a picture of it and its name), while the skier hangs in the air. A
/// bar shrinks to show the time left before one is picked anyway.
class TrickPicker extends StatelessWidget {
  const TrickPicker({
    super.key,
    required this.choices,
    required this.onPick,
    this.seconds = GameSettings.trickChoiceSeconds,
  });

  /// The tricks to show (nothing is shown while it's null).
  final ValueListenable<List<Trick>?> choices;
  final void Function(Trick trick) onPick;

  /// How long until a trick is picked anyway (for the bar).
  final double seconds;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<List<Trick>?>(
      valueListenable: choices,
      builder: (context, tricks, _) {
        if (tricks == null || tricks.isEmpty) return const SizedBox.shrink();
        final width = MediaQuery.sizeOf(context).width;
        // Bigger on an iPad, but always three across.
        final button = min(190.0, (width - 40) / 3);
        return TweenAnimationBuilder<double>(
          key: ObjectKey(tricks),
          tween: Tween(begin: 0, end: 1),
          duration: const Duration(milliseconds: 450),
          curve: Curves.easeOutBack,
          builder: (context, pop, child) =>
              Transform.scale(scale: pop, child: child),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const OutlinedTitle(
                'PICK A TRICK!',
                fill: Palette.yellow,
                fontSize: 36,
              ),
              const SizedBox(height: 10),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final trick in tricks)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: _TrickButton(
                        trick: trick,
                        size: button,
                        onTap: () => onPick(trick),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              // Time left: shrinks to nothing, then a trick is picked.
              TweenAnimationBuilder<double>(
                tween: Tween(begin: 1, end: 0),
                duration: Duration(milliseconds: (seconds * 1000).round()),
                builder: (context, left, _) => Container(
                  width: button * 3,
                  height: 14,
                  decoration: BoxDecoration(
                    color: Palette.snowHighlight,
                    borderRadius: BorderRadius.circular(7),
                    border: Border.all(color: Palette.ink, width: 3),
                  ),
                  alignment: Alignment.centerLeft,
                  child: FractionallySizedBox(
                    widthFactor: left,
                    child: Container(
                      decoration: BoxDecoration(
                        color: Palette.yellow,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// One trick on the bonus jump: its picture and name, on a white card.
class _TrickButton extends StatelessWidget {
  const _TrickButton({
    required this.trick,
    required this.size,
    required this.onTap,
  });

  final Trick trick;
  final double size;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final sheet = SkierSheet.loaded;
    return Semantics(
      button: true,
      label: trick.name,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: size,
          padding: const EdgeInsets.fromLTRB(5, 6, 5, 6),
          decoration: BoxDecoration(
            color: Palette.snowHighlight,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: Palette.ink, width: 4),
            boxShadow: const [
              BoxShadow(color: Palette.ink, offset: Offset(0, 6)),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox.square(
                dimension: size * 0.66,
                child: sheet == null
                    ? null
                    : CustomPaint(
                        painter: _FramePainter(
                          sheet,
                          sheet.frame(trick.pictureFrame),
                        ),
                      ),
              ),
              const SizedBox(height: 4),
              // The name: dark letters on a bright strip, a word a line
              // ("BALLERINA / BENNY"), each as big as fits.
              Container(
                height: size * 0.44,
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 4),
                decoration: BoxDecoration(
                  color: trick.signature ? Palette.yellow : Palette.skyLight,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (final line in nameLines(trick.name))
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            line,
                            style: TextStyle(
                              fontSize: size * 0.17,
                              height: 1.05,
                              fontWeight: FontWeight.w900,
                              color: Palette.ink,
                            ),
                          ),
                        ),
                      ),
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

/// A trick's name for its button, a word a line ("SURF'S UP!" →
/// "SURF'S", "UP"), at most two lines: a longer name keeps its end
/// together ("DOUBLE", "SUPER ZACK").
@visibleForTesting
List<String> nameLines(String name) {
  final words = name.replaceAll('!', '').trim().split(RegExp(r'\s+'));
  if (words.length <= 2) return words;
  final half = words.length ~/ 2;
  return [words.take(half).join(' '), words.skip(half).join(' ')];
}

/// Draws one skier frame as large as fits, in the middle.
class _FramePainter extends CustomPainter {
  _FramePainter(this.sheet, this.frame);

  final SkierSheet sheet;
  final SkierFrame frame;

  @override
  void paint(Canvas canvas, Size size) {
    final source = frame.source;
    final scale = min(size.width / source.width, size.height / source.height);
    final destination = Rect.fromCenter(
      center: size.center(Offset.zero),
      width: source.width * scale,
      height: source.height * scale,
    );
    canvas.drawImageRect(
      sheet.image,
      source,
      destination,
      Paint()..filterQuality = FilterQuality.medium,
    );
  }

  @override
  bool shouldRepaint(covariant _FramePainter old) => old.frame != frame;
}

/// On the bonus jump, once the word is spelled right: the word in a gold
/// banner just under the counters, so it stays on screen (the word is the
/// star) while the skier flies high and does their trick in the middle.
/// It drops in as the floating sign fades, and fades out with it.
class BonusWordBanner extends StatelessWidget {
  const BonusWordBanner({super.key, required this.flow});

  final WordFlow flow;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: flow,
      builder: (context, _) {
        final word = flow.word?.word;
        final show =
            word != null &&
            flow.isBonus &&
            flow.answer == Answer.correct &&
            (flow.phase == JumpPhase.result);
        return AnimatedSwitcher(
          duration: const Duration(milliseconds: 350),
          transitionBuilder: (child, animation) => FadeTransition(
            opacity: animation,
            child: ScaleTransition(
              scale: CurvedAnimation(
                parent: animation,
                curve: Curves.easeOutBack,
              ),
              child: child,
            ),
          ),
          child: show
              ? _BonusWord(key: ValueKey(word), word: word)
              : const SizedBox.shrink(),
        );
      },
    );
  }
}

class _BonusWord extends StatelessWidget {
  const _BonusWord({super.key, required this.word});

  final String word;

  @override
  Widget build(BuildContext context) {
    final size = (MediaQuery.sizeOf(context).width * 0.09).clamp(30.0, 60.0);
    return Container(
      key: const Key('bonusWordBanner'),
      margin: const EdgeInsets.only(top: 8),
      padding: EdgeInsets.symmetric(horizontal: size * 0.6, vertical: 4),
      decoration: BoxDecoration(
        color: Palette.snowHighlight,
        borderRadius: BorderRadius.circular(size * 0.5),
        border: Border.all(color: Palette.yellow, width: 4),
        boxShadow: const [BoxShadow(color: Palette.ink, offset: Offset(0, 4))],
      ),
      child: Text(
        word,
        style: TextStyle(
          fontSize: size,
          fontWeight: FontWeight.w900,
          letterSpacing: size * 0.08,
          color: Palette.pineDark,
        ),
      ),
    );
  }
}
