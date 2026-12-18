import 'package:material_ui/material_ui.dart';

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
