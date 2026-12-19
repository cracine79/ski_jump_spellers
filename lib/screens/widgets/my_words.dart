import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../../data/characters.dart';
import '../../game/theme.dart';
import '../../game/word_manager.dart';
import '../../logic/app_settings.dart';
import '../../logic/word_lists.dart';
import 'character_picture.dart';
import 'glossy_button.dart';

// "My Words": how the player is doing with the spelling list being
// played (only when a grown-up has typed one in).
//
//   ListProgressLoader  reads the player's results and keeps them fresh
//   MyWordsButton       the gold flag button on the start screen, with a
//                       ring that fills as words are mastered
//   showMyWords         the pop-up: the player's character climbing a
//                       snowy mountain to the test-day flag, every word
//                       (mastered ones with a gold star), and the sleeps
//                       left until the test
//   MountainClimb       that mountain (also on the results screen)
//   WordStar            one word as a chip

/// Gold, for the My Words button.
const GlossColors goldColors = GlossColors(
  top: Color(0xFFFFD84A),
  bottom: Color(0xFFFF9F1C),
  edge: Color(0xFFB8650B),
);

/// Builds with the progress of the list being played, or null while
/// there's no list (or the results haven't been read yet). Reads again
/// whenever the lists or the results change.
class ListProgressLoader extends StatefulWidget {
  const ListProgressLoader({super.key, required this.builder, this.statsStore});

  final Widget Function(BuildContext context, ListProgress? progress) builder;

  /// Where the player's results are read from (tests pass their own).
  final WordStatsStore? statsStore;

  @override
  State<ListProgressLoader> createState() => _ListProgressLoaderState();
}

class _ListProgressLoaderState extends State<ListProgressLoader> {
  late final WordStatsStore _store =
      widget.statsStore ?? DeviceWordStatsStore();
  Map<String, WordStats>? _stats;

  @override
  void initState() {
    super.initState();
    WordLists.revision.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    WordLists.revision.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    final stats = await _store.load();
    if (mounted) setState(() => _stats = stats);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([WordLists.lists, WordLists.activeId]),
      builder: (context, _) {
        final list = WordLists.active;
        final stats = _stats;
        return widget.builder(
          context,
          list == null || stats == null ? null : ListProgress(list, stats),
        );
      },
    );
  }
}

/// What to tell a child about the test: "3 sleeps until test day!",
/// "Test day tomorrow!", "It's test day! You've got this!", or, with
/// every word mastered, "You're ready!". Null with no test day.
String? sleepsText(ListProgress p) {
  final days = p.daysToTest;
  if (p.toGo == 0 && p.total > 0) return "You're ready! Every word mastered!";
  if (days == null || days < 0) return null;
  if (days == 0) return "It's test day! You've got this!";
  if (days == 1) return 'Test day tomorrow!';
  return '$days sleeps until test day!';
}

/// The round gold flag button, with a ring around it that fills up as the
/// list's words are mastered, and the days left until the test on a red
/// badge (in the last week).
class MyWordsButton extends StatelessWidget {
  const MyWordsButton({
    super.key,
    required this.progress,
    required this.size,
    required this.onPressed,
  });

  final ListProgress progress;
  final double size;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final days = progress.daysToTest;
    final badge = days != null && days >= 0 && days <= 7;
    final share = progress.total == 0
        ? 0.0
        : progress.mastered / progress.total;
    return SizedBox.square(
      dimension: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // The ring, just outside the button.
          Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(painter: _RingPainter(share)),
            ),
          ),
          Positioned.fill(
            child: Padding(
              padding: EdgeInsets.all(size * 0.06),
              child: GlossyRoundButton(
                icon: Icons.flag_rounded,
                label:
                    'My words: ${progress.masteredText}'
                    '${sleepsText(progress) == null ? '' : '. ${sleepsText(progress)}'}',
                colors: goldColors,
                size: size * 0.88,
                onPressed: onPressed,
              ),
            ),
          ),
          if (badge)
            Positioned(
              right: -size * 0.08,
              top: -size * 0.08,
              child: IgnorePointer(
                child: Container(
                  constraints: BoxConstraints(minWidth: size * 0.36),
                  height: size * 0.36,
                  padding: EdgeInsets.symmetric(horizontal: size * 0.06),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: Palette.red,
                    borderRadius: BorderRadius.circular(size),
                    border: Border.all(
                      color: LogoColors.navy,
                      width: max(2, size * 0.035),
                    ),
                  ),
                  child: Text(
                    days == 0 ? '!' : '$days',
                    style: TextStyle(
                      fontFamily: 'Fredoka',
                      fontWeight: FontWeight.w700,
                      fontSize: size * 0.22,
                      height: 1,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.share);

  /// 0 to 1: how much of the ring is filled.
  final double share;

  @override
  void paint(Canvas canvas, Size size) {
    final width = size.width * 0.07;
    final rect = (Offset.zero & size).deflate(width / 2);
    canvas.drawArc(
      rect,
      0,
      pi * 2,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..color = Colors.white.withValues(alpha: 0.75),
    );
    if (share <= 0) return;
    canvas.drawArc(
      rect,
      -pi / 2,
      pi * 2 * share.clamp(0.0, 1.0),
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..strokeCap = StrokeCap.round
        ..color = Palette.pine,
    );
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.share != share;
}

/// Opens the My Words pop-up for the list being played. [onPractice]
/// starts a run.
Future<void> showMyWords(
  BuildContext context, {
  required WordStatsStore? statsStore,
  required VoidCallback onPractice,
}) {
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Close',
    barrierColor: LogoColors.navy.withValues(alpha: 0.55),
    transitionDuration: const Duration(milliseconds: 380),
    pageBuilder: (context, _, _) => _MyWordsCard(
      statsStore: statsStore,
      onPractice: () {
        Navigator.of(context).pop();
        onPractice();
      },
    ),
    // Springs up from small, with a little bounce.
    transitionBuilder: (context, animation, _, child) => ScaleTransition(
      scale: CurvedAnimation(parent: animation, curve: Curves.elasticOut),
      child: FadeTransition(opacity: animation, child: child),
    ),
  );
}

class _MyWordsCard extends StatelessWidget {
  const _MyWordsCard({required this.statsStore, required this.onPractice});

  final WordStatsStore? statsStore;
  final VoidCallback onPractice;

  @override
  Widget build(BuildContext context) {
    final width = min(MediaQuery.sizeOf(context).width * 0.92, 460.0);
    return Center(
      child: Material(
        type: MaterialType.transparency,
        child: ListProgressLoader(
          statsStore: statsStore,
          builder: (context, progress) {
            if (progress == null) {
              return const SizedBox.square(
                dimension: 60,
                child: CircularProgressIndicator(color: Colors.white),
              );
            }
            return ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: width,
                maxHeight: MediaQuery.sizeOf(context).height * 0.86,
              ),
              child: _card(context, progress),
            );
          },
        ),
      ),
    );
  }

  Widget _card(BuildContext context, ListProgress progress) {
    final sleeps = sleepsText(progress);
    return Container(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF7FD3FF), Palette.skyLight, Palette.snow],
        ),
        borderRadius: BorderRadius.circular(32),
        border: Border.all(color: LogoColors.navy, width: 4),
        boxShadow: const [
          BoxShadow(color: LogoColors.navy, offset: Offset(0, 7)),
        ],
      ),
      child: Stack(
        children: [
          SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 30),
                    child: OutlinedLabel(
                      progress.list.name.toUpperCase(),
                      fontSize: 34,
                      fill: Palette.yellow,
                      outlineWidth: 8,
                    ),
                  ),
                ),
                if (sleeps != null) ...[
                  const SizedBox(height: 6),
                  _Pill(text: sleeps),
                ],
                const SizedBox(height: 10),
                ValueListenableBuilder<String>(
                  valueListenable: AppSettings.characterId,
                  builder: (context, _, _) => MountainClimb(
                    progress: progress,
                    character: AppSettings.character,
                  ),
                ),
                const SizedBox(height: 6),
                OutlinedLabel(
                  progress.toGo == 0
                      ? 'All ${progress.total} words mastered!'
                      : '${progress.mastered} of ${progress.total} '
                            'words mastered',
                  fontSize: 22,
                  fill: Colors.white,
                  outlineWidth: 5,
                ),
                const SizedBox(height: 12),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final w in progress.list.words)
                      WordStar(
                        word: w.word,
                        mastered: progress.isMastered(w.word),
                      ),
                  ],
                ),
                const SizedBox(height: 18),
                GlossyPillButton(
                  label: 'PRACTISE!',
                  width: 230,
                  height: 64,
                  colors: LogoColors.green,
                  onPressed: onPractice,
                ),
              ],
            ),
          ),
          Positioned(
            right: 8,
            top: 8,
            child: IconButton(
              tooltip: 'Close',
              iconSize: 26,
              style: IconButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: LogoColors.navy,
                side: const BorderSide(color: LogoColors.navy, width: 3),
              ),
              icon: const Icon(Icons.close_rounded),
              onPressed: () => Navigator.of(context).pop(),
            ),
          ),
        ],
      ),
    );
  }
}

/// A sunny yellow pill with navy writing.
class _Pill extends StatelessWidget {
  const _Pill({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
      decoration: BoxDecoration(
        color: Palette.yellow,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: LogoColors.navy, width: 3),
      ),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: const TextStyle(
          fontFamily: 'Fredoka',
          fontWeight: FontWeight.w700,
          fontSize: 18,
          color: LogoColors.navy,
        ),
      ),
    );
  }
}

/// One of the list's words: gold with a star once mastered, otherwise
/// snowy white with a snowflake.
class WordStar extends StatelessWidget {
  const WordStar({
    super.key,
    required this.word,
    required this.mastered,
    this.isNew = false,
  });

  final String word;
  final bool mastered;

  /// Just mastered (on the results screen): a little "NEW" on it.
  final bool isNew;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '$word${mastered ? ', mastered' : ''}',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.fromLTRB(8, 5, 12, 5),
        decoration: BoxDecoration(
          gradient: mastered
              ? const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xFFFFE680), Color(0xFFFFB627)],
                )
              : null,
          color: mastered ? null : Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: mastered ? const Color(0xFFB8650B) : Palette.snowShadow,
            width: 3,
          ),
          boxShadow: mastered
              ? [
                  BoxShadow(
                    color: Palette.yellow.withValues(alpha: 0.7),
                    blurRadius: 10,
                  ),
                ]
              : null,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              mastered ? Icons.star_rounded : Icons.ac_unit_rounded,
              size: 22,
              color: mastered ? const Color(0xFFE07B00) : Palette.sky,
            ),
            const SizedBox(width: 4),
            Text(
              word,
              style: TextStyle(
                fontFamily: 'Fredoka',
                fontWeight: FontWeight.w700,
                fontSize: 19,
                color: mastered ? LogoColors.navy : Palette.ink,
              ),
            ),
            if (isNew) ...[
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: BoxDecoration(
                  color: Palette.red,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: const Text(
                  'NEW',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w900,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// A snowy mountain with a winding trail up to a flag at the top ("TEST
/// DAY", or "DONE" with no test day). The player's character stands on
/// the trail: at the bottom with nothing mastered, at the flag with
/// everything. Each word is a marker on the trail (a gold star once
/// mastered).
class MountainClimb extends StatelessWidget {
  const MountainClimb({
    super.key,
    required this.progress,
    required this.character,
    this.height = 210,
  });

  final ListProgress progress;
  final SkiCharacter character;
  final double height;

  @override
  Widget build(BuildContext context) {
    final share = progress.total == 0
        ? 0.0
        : progress.mastered / progress.total;
    return LayoutBuilder(
      builder: (context, box) {
        final size = Size(box.maxWidth, height);
        final trail = MountainTrail(size);
        final at = trail.pointAt(share);
        final climber = height * 0.42;
        return Semantics(
          label: '${progress.masteredText}, climbing to the flag',
          excludeSemantics: true,
          child: SizedBox.fromSize(
            size: size,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned.fill(
                  child: CustomPaint(
                    painter: _MountainPainter(
                      trail: trail,
                      total: progress.total,
                      mastered: progress.mastered,
                      flag: progress.list.testDate == null
                          ? 'DONE!'
                          : 'TEST DAY',
                    ),
                  ),
                ),
                // The climber, standing on the trail. (Slides up when
                // more words are mastered.)
                TweenAnimationBuilder<Offset>(
                  tween: Tween(end: at),
                  duration: const Duration(milliseconds: 900),
                  curve: Curves.easeOutBack,
                  builder: (context, point, child) => Positioned(
                    left: point.dx - climber / 2,
                    top: point.dy - climber * 0.95,
                    width: climber,
                    height: climber,
                    child: child!,
                  ),
                  child: _Climber(character: character, size: climber),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// The player's character: their waving picture if they have one,
/// otherwise their face in a sticker.
class _Climber extends StatelessWidget {
  const _Climber({required this.character, required this.size});

  final SkiCharacter character;
  final double size;

  @override
  Widget build(BuildContext context) {
    if (character.waveFrames.isNotEmpty) {
      return Image.asset(
        character.waveFrames.first,
        fit: BoxFit.contain,
        alignment: Alignment.bottomCenter,
        excludeFromSemantics: true,
      );
    }
    return Align(
      alignment: Alignment.bottomCenter,
      child: CharacterPicture(character: character, size: size * 0.7),
    );
  }
}

/// Where the trail up the mountain goes: zig-zagging from the bottom left
/// to the peak.
class MountainTrail {
  MountainTrail(this.size);

  final Size size;

  /// The peak (where the flag stands).
  Offset get peak => Offset(size.width * 0.62, size.height * 0.2);

  /// The trail's corners, bottom to top.
  List<Offset> get points => [
    Offset(size.width * 0.14, size.height * 0.93),
    Offset(size.width * 0.66, size.height * 0.8),
    Offset(size.width * 0.34, size.height * 0.6),
    Offset(size.width * 0.7, size.height * 0.43),
    Offset(size.width * 0.5, size.height * 0.3),
    peak,
  ];

  /// The point [share] of the way along the trail (0 = bottom, 1 = top).
  Offset pointAt(double share) {
    final pts = points;
    final lengths = [
      for (var i = 1; i < pts.length; i++) (pts[i] - pts[i - 1]).distance,
    ];
    final total = lengths.fold(0.0, (a, b) => a + b);
    var left = total * share.clamp(0.0, 1.0);
    for (var i = 0; i < lengths.length; i++) {
      if (left <= lengths[i]) {
        return Offset.lerp(pts[i], pts[i + 1], left / lengths[i])!;
      }
      left -= lengths[i];
    }
    return pts.last;
  }
}

class _MountainPainter extends CustomPainter {
  _MountainPainter({
    required this.trail,
    required this.total,
    required this.mastered,
    required this.flag,
  });

  final MountainTrail trail;
  final int total, mastered;
  final String flag;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final peak = trail.peak;
    final outline = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.5
      ..strokeJoin = StrokeJoin.round
      ..color = LogoColors.navy;

    // A smaller mountain behind, on the left.
    final back = Path()
      ..moveTo(-w * 0.05, h)
      ..lineTo(w * 0.22, h * 0.36)
      ..lineTo(w * 0.5, h)
      ..close();
    canvas.drawPath(back, Paint()..color = const Color(0xFF9FB8EA));
    canvas.drawPath(back, outline);

    // The big mountain: blue-white rock with a snowy cap.
    final mountain = Path()
      ..moveTo(w * 0.04, h)
      ..lineTo(peak.dx, peak.dy)
      ..lineTo(w * 1.02, h)
      ..close();
    canvas.drawPath(
      mountain,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFDCE8FA), Color(0xFFB4C8F0)],
        ).createShader(Offset.zero & size),
    );
    final cap = Path()
      ..moveTo(peak.dx - w * 0.16, peak.dy + h * 0.3)
      ..lineTo(peak.dx, peak.dy)
      ..lineTo(peak.dx + w * 0.13, peak.dy + h * 0.3)
      ..quadraticBezierTo(
        peak.dx + w * 0.06,
        peak.dy + h * 0.24,
        peak.dx + w * 0.02,
        peak.dy + h * 0.33,
      )
      ..quadraticBezierTo(
        peak.dx - w * 0.04,
        peak.dy + h * 0.25,
        peak.dx - w * 0.08,
        peak.dy + h * 0.34,
      )
      ..close();
    canvas.drawPath(cap, Paint()..color = Colors.white);
    canvas.drawPath(mountain, outline);

    // Little pine trees at the bottom.
    for (final x in [0.08, 0.86, 0.94]) {
      _tree(canvas, Offset(w * x, h), h * 0.17);
    }

    // The trail: dashed, then solid where the climber has been.
    final pts = trail.points;
    final path = Path()..moveTo(pts.first.dx, pts.first.dy);
    for (final p in pts.skip(1)) {
      path.lineTo(p.dx, p.dy);
    }
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 7
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round
        ..color = Colors.white.withValues(alpha: 0.9),
    );

    // A marker for each word along the trail.
    for (var i = 0; i < total; i++) {
      final at = trail.pointAt((i + 1) / total);
      final done = i < mastered;
      if (i == total - 1) continue; // (The flag is the last one.)
      if (done) {
        _star(canvas, at, h * 0.055);
      } else {
        canvas.drawCircle(at, h * 0.024, Paint()..color = Colors.white);
        canvas.drawCircle(
          at,
          h * 0.024,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2
            ..color = Palette.snowShadow,
        );
      }
    }

    // The flag at the top.
    final poleTop = peak - Offset(0, h * 0.2);
    canvas.drawLine(
      peak,
      poleTop,
      Paint()
        ..strokeWidth = 4
        ..strokeCap = StrokeCap.round
        ..color = LogoColors.navy,
    );
    final label = TextPainter(
      text: TextSpan(
        text: flag,
        style: TextStyle(
          fontFamily: 'Fredoka',
          fontWeight: FontWeight.w700,
          fontSize: h * 0.065,
          color: Colors.white,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final flagRect = Rect.fromLTWH(
      poleTop.dx + 2,
      poleTop.dy,
      label.width + h * 0.08,
      label.height + h * 0.03,
    );
    final banner = Path()
      ..moveTo(flagRect.left, flagRect.top)
      ..lineTo(flagRect.right + h * 0.04, flagRect.top)
      ..lineTo(flagRect.right, flagRect.center.dy)
      ..lineTo(flagRect.right + h * 0.04, flagRect.bottom)
      ..lineTo(flagRect.left, flagRect.bottom)
      ..close();
    canvas.drawPath(banner, Paint()..color = Palette.red);
    canvas.drawPath(banner, outline..strokeWidth = 2.5);
    label.paint(
      canvas,
      Offset(flagRect.left + h * 0.035, flagRect.top + h * 0.015),
    );
  }

  void _tree(Canvas canvas, Offset base, double height) {
    final tree = Path()
      ..moveTo(base.dx - height * 0.35, base.dy)
      ..lineTo(base.dx, base.dy - height)
      ..lineTo(base.dx + height * 0.35, base.dy)
      ..close();
    canvas.drawPath(tree, Paint()..color = Palette.pine);
    canvas.drawPath(
      tree,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..strokeJoin = StrokeJoin.round
        ..color = LogoColors.navy,
    );
  }

  void _star(Canvas canvas, Offset c, double r) {
    final star = Path();
    for (var k = 0; k < 10; k++) {
      final rr = k.isEven ? r : r * 0.45;
      final a = k / 10 * pi * 2 - pi / 2;
      final p = c + Offset(cos(a) * rr, sin(a) * rr);
      k == 0 ? star.moveTo(p.dx, p.dy) : star.lineTo(p.dx, p.dy);
    }
    star.close();
    canvas.drawPath(star, Paint()..color = Palette.yellow);
    canvas.drawPath(
      star,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeJoin = StrokeJoin.round
        ..color = LogoColors.navy,
    );
  }

  @override
  bool shouldRepaint(_MountainPainter old) =>
      old.total != total || old.mastered != mastered || old.flag != flag;
}
