import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../data/characters.dart';
import '../logic/app_settings.dart';
import '../logic/word_choice.dart';
import '../logic/word_lists.dart';
import 'widgets/glossy_button.dart';
import 'widgets/start_widgets.dart';

/// The first screen a new player sees: "Pick your mountain!" Each grade is
/// a ski trail, rated like real ones (green circle → double black
/// diamond), with a character waving from its sign. Zack and Ruby say
/// hello at the top.
class GradeScreen extends StatefulWidget {
  /// [animate] is turned off in tests (the waving never stops).
  const GradeScreen({super.key, required this.next, this.animate = true});

  /// The screen to show once a grade is picked (the start screen).
  final Widget next;
  final bool animate;

  @override
  State<GradeScreen> createState() => _GradeScreenState();
}

/// One grade's trail.
class _Trail {
  const _Trail(this.grade, this.name, this.rating, this.character, this.color);

  final int grade;
  final String name;
  final TrailRating rating;
  final String character;
  final GlossColors color;
}

const _trails = [
  _Trail(1, 'Bunny Hill', TrailRating.green, 'penny', LogoColors.green),
  _Trail(2, 'Blue Run', TrailRating.blue, 'moose', LogoColors.blue),
  _Trail(3, 'Black Diamond', TrailRating.black, 'benny', LogoColors.purple),
  _Trail(4, 'Double Black', TrailRating.doubleBlack, 'yeti', LogoColors.red),
];

SkiCharacter _who(String id) => characters.firstWhere((c) => c.id == id);

class _GradeScreenState extends State<GradeScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _clock = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 100),
  );
  int? _picked;

  /// Seconds since the screen appeared (10 in tests: everything is in).
  double get _t => widget.animate ? _clock.value * 100 : 10;

  @override
  void initState() {
    super.initState();
    if (widget.animate) _clock.repeat();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    for (final c in characters) {
      for (final f in c.waveFrames) {
        precacheImage(AssetImage(f), context);
      }
    }
  }

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  Future<void> _pick(int grade) async {
    if (_picked != null) return;
    setState(() => _picked = grade);
    await AppSettings.setGrade(grade);
    await WordLists.setActive(WordChoice.grade(grade));
    // A moment to see the sign bounce before moving on.
    if (widget.animate) {
      await Future<void>.delayed(const Duration(milliseconds: 350));
    }
    if (!mounted) return;
    await Navigator.of(context)
        .pushReplacement(MaterialPageRoute<void>(builder: (_) => widget.next));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          Positioned.fill(
            child: Image.asset(
              'assets/Homepage/title/Background.png',
              fit: BoxFit.cover,
              alignment: Alignment.bottomCenter,
              excludeFromSemantics: true,
            ),
          ),
          Positioned.fill(child: Snowfall(far: true, animate: widget.animate)),
          SafeArea(
            child: AnimatedBuilder(
              animation: _clock,
              builder: (context, _) =>
                  LayoutBuilder(builder: (context, box) => _page(box)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _page(BoxConstraints box) {
    // Everything fits one screen: the signs share what the header leaves.
    // On big screens (iPads) it all grows, up to 1.6 times phone size, and
    // sits in the middle rather than crowding the top.
    final grow = min(box.maxWidth / 500, box.maxHeight / 900).clamp(1.0, 1.6);
    final width = min(box.maxWidth - 32, 460.0 * grow);
    final header = min(170.0 * grow, box.maxHeight * 0.24);
    final footer = 34.0 * grow;
    final gap = 12.0 * grow;
    final signHeight = min(
      120.0 * grow,
      (box.maxHeight - header - footer - gap * 5) / 4,
    );
    return Center(
      child: SizedBox(
        width: width,
        child: Column(
          children: [
            const Spacer(),
            SizedBox(
              height: header,
              child: _Greeting(t: _t),
            ),
            for (final (i, trail) in _trails.indexed) ...[
              SizedBox(height: gap),
              _slideIn(
                i,
                _Sign(
                  trail: trail,
                  height: signHeight,
                  t: _t,
                  picked: _picked == trail.grade,
                  onTap: () => _pick(trail.grade),
                ),
              ),
            ],
            const Spacer(flex: 2),
            SizedBox(
              height: footer,
              child: Center(
                child: OutlinedLabel(
                  'You can pick other words any time.',
                  fontSize: 16 * grow,
                  outlineWidth: 3.5 * grow,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// The signs slide in from the side one after another, with a little
  /// overshoot.
  Widget _slideIn(int i, Widget child) {
    final start = 0.15 + i * 0.12;
    final p = ((_t - start) / 0.45).clamp(0.0, 1.0);
    final eased = Curves.easeOutBack.transform(p);
    final from = i.isEven ? -1.0 : 1.0;
    return Opacity(
      opacity: p.clamp(0.0, 1.0),
      child: FractionalTranslation(
        translation: Offset(from * (1 - eased), 0),
        child: child,
      ),
    );
  }
}

/// "Pick your mountain!" between Zack and Ruby, waving.
class _Greeting extends StatelessWidget {
  const _Greeting({required this.t});

  final double t;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final h = box.maxHeight;
        final skier = h * 0.82;
        return Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            _Waver(character: _who('skier'), height: skier, t: t),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: OutlinedLabel(
                      'PICK YOUR',
                      fontSize: h * 0.2,
                      fill: const Color(0xFFFFD84A),
                    ),
                  ),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: OutlinedLabel(
                      'MOUNTAIN!',
                      fontSize: h * 0.24,
                      fill: const Color(0xFFFFD84A),
                    ),
                  ),
                  SizedBox(height: h * 0.04),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: OutlinedLabel(
                      'What grade are you in?',
                      fontSize: h * 0.12,
                      outlineWidth: h * 0.03,
                    ),
                  ),
                ],
              ),
            ),
            _Waver(
              character: _who('ruby'),
              height: skier,
              t: t + 0.6, // Not quite in step with Zack.
              flip: true,
            ),
          ],
        );
      },
    );
  }
}

/// A character waving (their two wave pictures, swapped now and then),
/// with a gentle bob.
class _Waver extends StatelessWidget {
  const _Waver({
    required this.character,
    required this.height,
    required this.t,
    this.flip = false,
  });

  final SkiCharacter character;
  final double height;
  final double t;
  final bool flip;

  @override
  Widget build(BuildContext context) {
    final frame = IdleSkier.frameAt(t);
    final bob = (1 - cos(t * 2 * pi / IdleSkier.bobTime)) / 2 * 3;
    Widget picture = Image.asset(
      character.waveFrames[frame],
      height: height,
      width: height * character.waveAspect,
      gaplessPlayback: true,
      filterQuality: FilterQuality.medium,
      excludeFromSemantics: true,
    );
    if (flip) {
      picture = Transform.flip(flipX: true, child: picture);
    }
    return Transform.translate(offset: Offset(0, -bob), child: picture);
  }
}

/// One trail sign: the rating symbol, "2nd grade" and the trail's name,
/// with its character waving from the end. Tapping it picks the grade.
class _Sign extends StatefulWidget {
  const _Sign({
    required this.trail,
    required this.height,
    required this.t,
    required this.picked,
    required this.onTap,
  });

  final _Trail trail;
  final double height;
  final double t;
  final bool picked;
  final VoidCallback onTap;

  @override
  State<_Sign> createState() => _SignState();
}

class _SignState extends State<_Sign> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final trail = widget.trail;
    final h = widget.height;
    final label = '${WordChoice.ordinal(trail.grade)} grade';
    final scale = widget.picked ? 1.06 : (_down ? 0.96 : 1.0);
    final character = _who(trail.character);
    final figure = h * 1.12 * character.waveAspect;
    return Semantics(
      button: true,
      label: '$label, ${trail.name}',
      excludeSemantics: true,
      child: GestureDetector(
        onTapDown: (_) => setState(() => _down = true),
        onTapCancel: () => setState(() => _down = false),
        onTapUp: (_) => setState(() => _down = false),
        onTap: widget.onTap,
        child: AnimatedScale(
          scale: scale,
          duration: const Duration(milliseconds: 140),
          curve: Curves.easeOutBack,
          child: SizedBox(
            height: h,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                // The sign board.
                Positioned.fill(
                  right: h * 0.35,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [trail.color.top, trail.color.bottom],
                      ),
                      borderRadius: BorderRadius.circular(h * 0.28),
                      border: Border.all(color: LogoColors.navy, width: 4),
                      boxShadow: [
                        BoxShadow(
                          color: trail.color.edge,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: Padding(
                      padding: EdgeInsets.only(
                        left: h * 0.14,
                        // The text stops before the character.
                        right: max(h * 0.5, figure - h * 0.35 + 8),
                      ),
                      child: Row(
                        children: [
                          _RatingBadge(rating: trail.rating, size: h * 0.62),
                          SizedBox(width: h * 0.14),
                          Expanded(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: OutlinedLabel(
                                    label,
                                    fontSize: h * 0.34,
                                  ),
                                ),
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: OutlinedLabel(
                                    trail.name,
                                    fontSize: h * 0.2,
                                    fill: const Color(0xFFFFF4C2),
                                    outlineWidth: h * 0.045,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                // The character, standing at the end of the sign.
                Positioned(
                  right: 0,
                  bottom: -h * 0.06,
                  child: _Waver(
                    character: character,
                    height: h * 1.12,
                    // Each one waves at a different moment.
                    t: widget.t + trail.grade * 0.9,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// How hard a trail is, as on real ski signs.
enum TrailRating { green, blue, black, doubleBlack }

/// The rating symbol on a white disc: green circle, blue square, black
/// diamond, or two black diamonds.
class _RatingBadge extends StatelessWidget {
  const _RatingBadge({required this.rating, required this.size});

  final TrailRating rating;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: Colors.white,
        shape: BoxShape.circle,
        border: Border.all(color: LogoColors.navy, width: 3.5),
      ),
      child: CustomPaint(painter: _RatingPainter(rating)),
    );
  }
}

class _RatingPainter extends CustomPainter {
  _RatingPainter(this.rating);

  final TrailRating rating;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final s = size.width;
    final fill = Paint();
    switch (rating) {
      case TrailRating.green:
        canvas.drawCircle(c, s * 0.27, fill..color = const Color(0xFF2EA043));
      case TrailRating.blue:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(center: c, width: s * 0.48, height: s * 0.48),
            Radius.circular(s * 0.05),
          ),
          fill..color = const Color(0xFF1E6FD9),
        );
      case TrailRating.black:
        _diamond(canvas, c, s * 0.32, fill..color = const Color(0xFF111111));
      case TrailRating.doubleBlack:
        fill.color = const Color(0xFF111111);
        _diamond(canvas, c.translate(-s * 0.15, 0), s * 0.21, fill);
        _diamond(canvas, c.translate(s * 0.15, 0), s * 0.21, fill);
    }
  }

  void _diamond(Canvas canvas, Offset c, double r, Paint paint) {
    canvas.drawPath(
      Path()
        ..moveTo(c.dx, c.dy - r)
        ..lineTo(c.dx + r * 0.8, c.dy)
        ..lineTo(c.dx, c.dy + r)
        ..lineTo(c.dx - r * 0.8, c.dy)
        ..close(),
      paint,
    );
  }

  @override
  bool shouldRepaint(_RatingPainter old) => old.rating != rating;
}
