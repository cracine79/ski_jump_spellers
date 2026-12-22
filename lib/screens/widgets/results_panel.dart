import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/characters.dart';
import '../../game/theme.dart';
import '../../logic/app_settings.dart';
import '../../logic/badges.dart';
import '../../logic/high_scores.dart';
import '../../logic/run_rating.dart';
import '../../logic/run_stats.dart';
import '../../logic/word_lists.dart';
import '../../models/spelling_word.dart';
import '../../services/sound_effects.dart';
import 'badge_medal.dart';
import 'character_picture.dart';
import 'initials_entry.dart';
import 'my_words.dart';
import 'storybook.dart';

/// What was saved on the device when the run ended: the new lifetime
/// totals, any characters those stars unlocked, and any badges earned.
class SavedTotals {
  const SavedTotals({
    required this.stars,
    required this.snowflakes,
    this.unlocked = const [],
    this.badges = const [],
    this.highScorePlace,
    this.lastInitials = '',
  });

  final int stars, snowflakes;
  final List<SkiCharacter> unlocked;
  final List<EarnedBadge> badges;

  /// The run's place on its high score board (1 = best), or null if it
  /// didn't make the top 5.
  final int? highScorePlace;

  /// The initials entered last time, to fill in.
  final String lastInitials;
}

/// The results, shown when the run ends (at the finish line, or early if
/// the last life is lost): 0 to 3 stars (see RunRating), the score, best streak, stars
/// and snowflakes collected, and the words to practice, each spelled
/// right with its tricky letters picked out and a button to hear it.
///
/// It's always cheerful: even a tough run earns a star and a kind word.
/// If the stars unlocked a new character, a big reveal plays on top.
class ResultsPanel extends StatefulWidget {
  const ResultsPanel({
    super.key,
    required this.stats,
    required this.onPlayAgain,
    required this.onHome,
    this.onCharacters,
    this.missedWords = _none,
    this.onSpeak,
    this.saved,
    this.listProgress,
    this.newlyMastered,
    this.onInitials,
  });

  final RunStats stats;

  /// The words missed this run (asked for when the results appear).
  final List<SpellingWord> Function() missedWords;

  /// How the spelling list being played is going, after this run (null
  /// for the built-in words). Asked for when the results appear.
  final ListProgress? Function()? listProgress;

  /// The words mastered this run.
  final List<String> Function()? newlyMastered;

  /// Saves the initials typed for a high score (asked for when the run
  /// makes the board).
  final ValueChanged<String>? onInitials;

  /// Says a word out loud (the speaker buttons).
  final ValueChanged<String>? onSpeak;

  /// The lifetime totals, once this run has been added (null until then).
  final ValueListenable<SavedTotals?>? saved;

  final VoidCallback onPlayAgain;
  final VoidCallback onHome;
  final VoidCallback? onCharacters;

  static List<SpellingWord> _none() => const [];

  @override
  State<ResultsPanel> createState() => _ResultsPanelState();
}

class _ResultsPanelState extends State<ResultsPanel>
    with SingleTickerProviderStateMixin {
  /// Plays once when the results appear: the stars pop in one by one.
  late final AnimationController _intro = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  );

  List<SpellingWord> _missed = const [];
  ListProgress? _progress;
  List<String> _newlyMastered = const [];

  /// How many of the newly unlocked characters have been revealed and
  /// waved away.
  int _revealsDone = 0;

  /// True once the new badges (if any) have been shown and waved away.
  bool _badgesShown = false;

  /// True once the high score initials are in (or skipped).
  bool _initialsDone = false;

  /// The initials typed for this run's high score.
  String? _initials;

  @override
  void initState() {
    super.initState();
    widget.stats.addListener(_onStats);
    _onStats();
  }

  @override
  void dispose() {
    widget.stats.removeListener(_onStats);
    _intro.dispose();
    super.dispose();
  }

  void _onStats() {
    if (widget.stats.ended && !_intro.isAnimating && _intro.value == 0) {
      setState(() {
        _missed = widget.missedWords();
        _progress = widget.listProgress?.call();
        _newlyMastered = widget.newlyMastered?.call() ?? const [];
      });
      _intro.forward();
    }
  }

  @override
  Widget build(BuildContext context) {
    final visible = widget.stats.ended;
    return IgnorePointer(
      ignoring: !visible,
      child: AnimatedOpacity(
        opacity: visible ? 1 : 0,
        duration: const Duration(milliseconds: 400),
        child: visible ? _screen() : const SizedBox.shrink(),
      ),
    );
  }

  Widget _screen() {
    final saved = widget.saved;
    return Stack(
      fit: StackFit.expand,
      children: [
        // A bright sky, with the sunset glow at the bottom (a golden glow
        // for a champion: the bonus word was right).
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: widget.stats.bonusWordRight == true
                  ? const [
                      Palette.sky,
                      Palette.skyLight,
                      Color(0xFFFFE07A),
                      Color(0xFFFFB020),
                    ]
                  : const [
                      Palette.sky,
                      Palette.skyLight,
                      Palette.sunsetLilac,
                      Palette.sunsetPink,
                    ],
              stops: const [0, 0.45, 0.8, 1],
            ),
          ),
        ),
        AnimatedBuilder(
          animation: _intro,
          builder: (context, _) =>
              CustomPaint(painter: _SparklePainter(_intro.value)),
        ),
        SafeArea(
          child: Column(
            children: [
              Expanded(
                child: Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(18, 12, 18, 12),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 460),
                      child: saved == null
                          ? _content(null)
                          : ValueListenableBuilder<SavedTotals?>(
                              valueListenable: saved,
                              builder: (context, totals, _) => _content(totals),
                            ),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 4, 18, 12),
                child: _buttons(),
              ),
            ],
          ),
        ),
        if (saved != null)
          ValueListenableBuilder<SavedTotals?>(
            valueListenable: saved,
            builder: (context, totals, _) {
              final unlocked = totals?.unlocked ?? const [];
              if (_revealsDone >= unlocked.length) {
                // New characters first, then new badges.
                final badges = totals?.badges ?? const [];
                if (badges.isEmpty || _badgesShown) {
                  // Then the initials, for a high score.
                  final place = totals?.highScorePlace;
                  if (place == null ||
                      _initialsDone ||
                      widget.onInitials == null) {
                    return const SizedBox.shrink();
                  }
                  return InitialsEntry(
                    place: place,
                    start: totals!.lastInitials,
                    onSave: (initials) {
                      widget.onInitials!(initials);
                      setState(() {
                        _initials = initials;
                        _initialsDone = true;
                      });
                    },
                    onSkip: () => setState(() => _initialsDone = true),
                  );
                }
                return BadgeReveal(
                  badges: badges,
                  onDone: () => setState(() => _badgesShown = true),
                );
              }
              return UnlockReveal(
                key: ValueKey(unlocked[_revealsDone].id),
                character: unlocked[_revealsDone],
                onDone: () => setState(() => _revealsDone++),
              );
            },
          ),
      ],
    );
  }

  Widget _content(SavedTotals? totals) {
    final stats = widget.stats;
    final stars = RunRating.starsFor(stats);
    final cheer = RunRating.cheer(
      stars,
      finished: stats.finishedCourse,
      courseLength: stats.courseLength,
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _StarRow(stars: stars, intro: _intro),
        const SizedBox(height: 6),
        FittedBox(
          child: OutlinedTitle(cheer.title, fill: Palette.yellow, fontSize: 46),
        ),
        const SizedBox(height: 4),
        Text(
          cheer.message,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w800,
            color: Palette.ink,
          ),
        ),
        if (stats.bonusWordRight != null) ...[
          const SizedBox(height: 10),
          _BonusRibbon(right: stats.bonusWordRight!),
        ],
        if (totals?.highScorePlace != null) ...[
          const SizedBox(height: 12),
          _HighScoreRibbon(
            place: totals!.highScorePlace!,
            board: ScoreBoard.forWords(stats.courseLength),
            initials: _initials,
          ),
        ],
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: _StatTile(
                icon: Icons.emoji_events_rounded,
                color: Palette.orange,
                label: 'Score',
                value: '${stats.totalScore}',
                // Where it came from: spelling, snowflakes, bonus word.
                note:
                    '${stats.score} + ${stats.snowflakePoints} ❄'
                    '${stats.bonusPoints > 0 ? ' + ${stats.bonusPoints}' : ''}',
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _StatTile(
                icon: Icons.local_fire_department_rounded,
                color: Palette.red,
                label: 'Best streak',
                value: '${stats.bestStreak}',
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _StatTile(
                icon: Icons.star_rounded,
                color: Palette.yellow,
                label: 'Stars',
                value: '+$stars',
                note: totals == null ? null : '${totals.stars} in all',
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _StatTile(
                icon: Icons.speed_rounded,
                color: Palette.sky,
                label: 'Top speed',
                value: '${stats.topSpeed.round()} mph',
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _StatTile(
                icon: Icons.downhill_skiing_rounded,
                color: Palette.pine,
                label: 'Longest jump',
                value: stats.longestJump == 0 ? '–' : '${stats.longestJump} ft',
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _snowflakes(totals),
        if (totals != null && totals.badges.isNotEmpty) ...[
          const SizedBox(height: 16),
          _badges(totals.badges),
        ],
        if (_progress != null) ...[
          const SizedBox(height: 16),
          _listClimb(_progress!),
        ],
        const SizedBox(height: 16),
        _practice(),
      ],
    );
  }

  /// The spelling list's mountain: words mastered this run, and the
  /// player's character further up the trail.
  Widget _listClimb(ListProgress progress) {
    final fresh = _newlyMastered;
    final title = fresh.isEmpty
        ? (progress.toGo == 0 ? 'Every word mastered!' : 'Keep climbing!')
        : fresh.length == 1
        ? '1 new word mastered!'
        : '${fresh.length} new words mastered!';
    return _Sticker(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 14),
      child: Column(
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: OutlinedTitle(title, fill: Palette.yellow, fontSize: 30),
          ),
          const SizedBox(height: 6),
          MountainClimb(
            progress: progress,
            character: AppSettings.character,
            height: 160,
          ),
          const SizedBox(height: 4),
          Text(
            '${progress.list.name}: ${progress.masteredText}',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: Palette.ink,
            ),
          ),
          if (fresh.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final w in fresh)
                  WordStar(word: w, mastered: true, isNew: true),
              ],
            ),
          ],
        ],
      ),
    );
  }

  /// The badges earned this run.
  Widget _badges(List<EarnedBadge> badges) {
    return _Sticker(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 14),
      child: Column(
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: OutlinedTitle(
              badges.length == 1 ? 'New badge!' : 'New badges!',
              fill: Palette.yellow,
              fontSize: 30,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 14,
            runSpacing: 12,
            children: [
              for (final b in badges)
                SizedBox(
                  width: 96,
                  child: Column(
                    children: [
                      BadgeMedal(badge: b.badge, level: b.level, size: 64),
                      const SizedBox(height: 4),
                      Text(
                        b.badge.nameAt(b.level),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: Palette.ink,
                          height: 1.1,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  /// Play Again, with Characters and Home under it. Kept at the bottom
  /// of the screen so they're always in reach, however long the list.
  Widget _buttons() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ChunkyButton(
          label: 'Play Again',
          height: 76,
          fontSize: 36,
          onPressed: widget.onPlayAgain,
        ),
        const SizedBox(height: 10),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (widget.onCharacters != null) ...[
              Flexible(
                child: FittedBox(
                  child: ChunkyButton(
                    label: 'Characters',
                    color: Palette.sunsetPurple,
                    width: 200,
                    height: 58,
                    fontSize: 26,
                    onPressed: widget.onCharacters!,
                  ),
                ),
              ),
              const SizedBox(width: 12),
            ],
            Flexible(
              child: FittedBox(
                child: ChunkyButton(
                  label: 'Home',
                  color: Palette.skyDeep,
                  width: 150,
                  height: 58,
                  fontSize: 26,
                  onPressed: widget.onHome,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  /// "+12 snowflakes", with the lifetime total underneath once saved.
  Widget _snowflakes(SavedTotals? totals) {
    return _Sticker(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.ac_unit_rounded, color: Palette.sky, size: 30),
          const SizedBox(width: 8),
          Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: OutlinedTitle(
                '+${widget.stats.snowflakesEarned} snowflakes',
                fill: Palette.skyLight,
                fontSize: 26,
              ),
            ),
          ),
          if (totals != null) ...[
            const SizedBox(width: 8),
            Text(
              '(${totals.snowflakes} in all)',
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: Palette.ink,
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// The missed words, spelled right, or a well-done if there were none.
  Widget _practice() {
    if (_missed.isEmpty) {
      return _Sticker(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.check_circle_rounded,
              color: Palette.pine,
              size: 30,
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                widget.stats.wordsTried == 0
                    ? 'Ready for your first word!'
                    : 'Every word spelled right!',
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: Palette.ink,
                ),
              ),
            ),
          ],
        ),
      );
    }
    return _Sticker(
      padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            "Let's practice these!",
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w900,
              color: Palette.ink,
            ),
          ),
          const Text(
            'The tricky letters are in orange.',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: Palette.ink,
            ),
          ),
          const SizedBox(height: 6),
          for (final w in _missed)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  Expanded(child: TrickyWord(word: w)),
                  RoundChunkyButton(
                    icon: Icons.volume_up_rounded,
                    label: 'Hear ${w.word}',
                    size: 48,
                    onPressed: () => widget.onSpeak?.call(w.word),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// A word spelled right, with its tricky letters (the ones that were
/// missing) highlighted in orange.
class TrickyWord extends StatelessWidget {
  const TrickyWord({super.key, required this.word, this.fontSize = 32});

  final SpellingWord word;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final game = word.game;
    final base = TextStyle(
      fontSize: fontSize,
      fontWeight: FontWeight.w900,
      color: Palette.ink,
      letterSpacing: 1.5,
    );
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Text.rich(
        TextSpan(
          style: base,
          children: [
            TextSpan(text: game.before),
            TextSpan(
              text: game.missing,
              style: TextStyle(
                color: Palette.orange,
                background: Paint()
                  ..color = Palette.yellow.withValues(alpha: 0.35),
                shadows: const [
                  Shadow(color: Palette.ink, offset: Offset(0, 2)),
                ],
              ),
            ),
            TextSpan(text: game.after),
          ],
        ),
        semanticsLabel: word.word,
      ),
    );
  }
}

/// Three big stars; the ones earned pop in one after another, the rest
/// stay as pale outlines.
class _StarRow extends StatelessWidget {
  const _StarRow({required this.stars, required this.intro});

  final int stars;
  final Animation<double> intro;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '$stars ${stars == 1 ? 'star' : 'stars'}',
      excludeSemantics: true,
      child: AnimatedBuilder(
        animation: intro,
        builder: (context, _) => Row(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (var i = 0; i < 3; i++)
              Padding(
                // The middle star sits a little higher and bigger.
                padding: EdgeInsets.only(bottom: i == 1 ? 14 : 0),
                child: _star(i),
              ),
          ],
        ),
      ),
    );
  }

  Widget _star(int i) {
    final size = i == 1 ? 84.0 : 66.0;
    final earned = i < stars;
    // Each earned star pops in during its own slice of the intro.
    final start = 0.15 + i * 0.22;
    final t = ((intro.value - start) / 0.3).clamp(0.0, 1.0);
    final pop = earned ? Curves.elasticOut.transform(t) : 1.0;
    return SizedBox.square(
      dimension: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Icon(
            Icons.star_rounded,
            size: size,
            color: Palette.snowHighlight.withValues(alpha: 0.6),
            shadows: const [
              Shadow(color: Palette.inkSoft, offset: Offset(0, 3)),
            ],
          ),
          if (earned)
            Transform.scale(
              scale: pop,
              child: Transform.rotate(
                angle: (1 - t) * -0.6,
                child: Icon(
                  Icons.star_rounded,
                  size: size,
                  color: Palette.yellow,
                  shadows: const [
                    Shadow(color: Palette.ink, offset: Offset(0, 4)),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.icon,
    required this.color,
    required this.label,
    required this.value,
    this.note,
  });

  final IconData icon;
  final Color color;
  final String label, value;
  final String? note;

  @override
  Widget build(BuildContext context) {
    return _Sticker(
      padding: const EdgeInsets.fromLTRB(6, 8, 6, 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            color: color,
            size: 32,
            shadows: const [Shadow(color: Palette.ink, offset: Offset(0, 2))],
          ),
          FittedBox(child: OutlinedTitle(value, fill: color, fontSize: 30)),
          FittedBox(
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: Palette.ink,
              ),
            ),
          ),
          SizedBox(
            height: 18,
            child: note == null
                ? null
                : FittedBox(
                    child: Text(
                      note!,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: Palette.ink,
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

/// "NEW HIGH SCORE!" (for the best on the board) or "#3 high score!",
/// on a gold card that bounces in, with which board it's on.
class _HighScoreRibbon extends StatelessWidget {
  const _HighScoreRibbon({
    required this.place,
    required this.board,
    this.initials,
  });

  final int place;
  final ScoreBoard board;

  /// The player's initials, once typed.
  final String? initials;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 900),
      curve: Curves.elasticOut,
      builder: (context, t, child) => Transform.scale(scale: t, child: child),
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFFFFE07A), Color(0xFFFFB020)],
          ),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: Palette.ink, width: 3),
          boxShadow: const [
            BoxShadow(color: Palette.ink, offset: Offset(0, 5)),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.emoji_events_rounded,
              size: 40,
              color: Palette.snowHighlight,
              shadows: [Shadow(color: Palette.ink, offset: Offset(0, 2))],
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: OutlinedTitle(
                      place == 1 ? 'NEW HIGH SCORE!' : '#$place HIGH SCORE!',
                      fill: Palette.snowHighlight,
                      fontSize: 30,
                    ),
                  ),
                  Text(
                    '${initials == null ? '' : '$initials · '}'
                    'on the ${board.title} board (${board.wordsText})',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: Palette.ink,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A white rounded card with a thick outline and a solid shadow.
class _Sticker extends StatelessWidget {
  const _Sticker({
    required this.child,
    this.padding = const EdgeInsets.all(12),
  });

  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: Palette.snowHighlight,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: Palette.ink, width: 3),
        boxShadow: const [BoxShadow(color: Palette.ink, offset: Offset(0, 5))],
      ),
      child: child,
    );
  }
}

/// Little twinkling stars and snowflakes scattered over the sky.
class _SparklePainter extends CustomPainter {
  _SparklePainter(this.t);

  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final random = Random(7); // Same spots every time.
    for (var i = 0; i < 28; i++) {
      final p = Offset(
        random.nextDouble() * size.width,
        random.nextDouble() * size.height,
      );
      final phase = random.nextDouble();
      final glow = 0.35 + 0.35 * sin((t * 3 + phase) * pi * 2);
      final r = 3 + random.nextDouble() * 5;
      final paint = Paint()
        ..color = Palette.snowHighlight.withValues(alpha: glow.clamp(0, 1));
      // A four-pointed twinkle.
      final path = Path()
        ..moveTo(p.dx, p.dy - r * 2)
        ..quadraticBezierTo(p.dx, p.dy, p.dx + r * 2, p.dy)
        ..quadraticBezierTo(p.dx, p.dy, p.dx, p.dy + r * 2)
        ..quadraticBezierTo(p.dx, p.dy, p.dx - r * 2, p.dy)
        ..quadraticBezierTo(p.dx, p.dy, p.dx, p.dy - r * 2);
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _SparklePainter old) => old.t != t;
}

/// The big reveal for a newly unlocked character: spinning sunbeams,
/// the character bouncing in, its name, and a button to carry on.
class UnlockReveal extends StatefulWidget {
  const UnlockReveal({
    super.key,
    required this.character,
    required this.onDone,
  });

  final SkiCharacter character;
  final VoidCallback onDone;

  @override
  State<UnlockReveal> createState() => _UnlockRevealState();
}

class _UnlockRevealState extends State<UnlockReveal>
    with TickerProviderStateMixin {
  late final AnimationController _pop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..forward();

  /// Keeps the sunbeams turning.
  late final AnimationController _spin = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 12),
  )..repeat();

  @override
  void initState() {
    super.initState();
    // A fanfare as they bounce in, then their own sound.
    MenuSounds.fanfare();
    Future<void>.delayed(const Duration(milliseconds: 1300), () {
      if (mounted) MenuSounds.animal(widget.character);
    });
  }

  @override
  void dispose() {
    _pop.dispose();
    _spin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Palette.ink.withValues(alpha: 0.7),
      child: SafeArea(
        child: AnimatedBuilder(
          animation: Listenable.merge([_pop, _spin]),
          builder: (context, _) {
            final p = _pop.value;
            final pop = Curves.elasticOut.transform(
              ((p - 0.1) / 0.9).clamp(0.0, 1.0),
            );
            return Stack(
              alignment: Alignment.center,
              children: [
                Opacity(
                  opacity: Curves.easeOut.transform(p),
                  child: CustomPaint(
                    size: Size.infinite,
                    painter: _SunbeamPainter(_spin.value),
                  ),
                ),
                SingleChildScrollView(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Transform.scale(
                        scale: 0.6 + 0.4 * Curves.easeOutBack.transform(p),
                        child: const FittedBox(
                          child: OutlinedTitle(
                            'NEW FRIEND!',
                            fill: Palette.yellow,
                            fontSize: 50,
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Transform.scale(
                        scale: pop,
                        child: CharacterPicture(
                          character: widget.character,
                          size: 170,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Opacity(
                        opacity: ((p - 0.4) / 0.3).clamp(0.0, 1.0),
                        child: Column(
                          children: [
                            FittedBox(
                              child: OutlinedTitle(
                                widget.character.name,
                                fill: Palette.snowHighlight,
                                fontSize: 38,
                              ),
                            ),
                            const SizedBox(height: 4),
                            const Text(
                              'unlocked! Find them in Characters.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                                color: Palette.snowHighlight,
                              ),
                            ),
                            const SizedBox(height: 22),
                            ChunkyButton(
                              label: 'Yay!',
                              color: Palette.pine,
                              onPressed: widget.onDone,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// The big moment for new badges: sunbeams, then each badge popping in
/// one after another with its name, and a button to carry on.
class BadgeReveal extends StatefulWidget {
  const BadgeReveal({super.key, required this.badges, required this.onDone});

  final List<EarnedBadge> badges;
  final VoidCallback onDone;

  @override
  State<BadgeReveal> createState() => _BadgeRevealState();
}

class _BadgeRevealState extends State<BadgeReveal>
    with TickerProviderStateMixin {
  /// Each badge gets this long to pop in, after the one before.
  static const _perBadge = 0.35;

  late final AnimationController _pop = AnimationController(
    vsync: this,
    duration: Duration(
      milliseconds: (900 + widget.badges.length * _perBadge * 1000).round(),
    ),
  )..forward();

  late final AnimationController _spin = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 12),
  )..repeat();

  @override
  void initState() {
    super.initState();
    MenuSounds.fanfare();
  }

  @override
  void dispose() {
    _pop.dispose();
    _spin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final count = widget.badges.length;
    final seconds = _pop.duration!.inMilliseconds / 1000;
    return Material(
      color: Palette.ink.withValues(alpha: 0.7),
      child: SafeArea(
        child: AnimatedBuilder(
          animation: Listenable.merge([_pop, _spin]),
          builder: (context, _) {
            final p = _pop.value;
            final now = p * seconds;
            // The button comes in once every badge has popped in.
            final buttonIn = ((now - 0.3 - count * _perBadge) / 0.3).clamp(
              0.0,
              1.0,
            );
            return Stack(
              alignment: Alignment.center,
              children: [
                Opacity(
                  opacity: Curves.easeOut.transform(p.clamp(0.0, 1.0)),
                  child: CustomPaint(
                    size: Size.infinite,
                    painter: _SunbeamPainter(_spin.value),
                  ),
                ),
                SingleChildScrollView(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Transform.scale(
                        scale:
                            0.6 +
                            0.4 *
                                Curves.easeOutBack.transform(
                                  (now / 0.4).clamp(0.0, 1.0),
                                ),
                        child: FittedBox(
                          child: OutlinedTitle(
                            count == 1 ? 'NEW BADGE!' : 'NEW BADGES!',
                            fill: Palette.yellow,
                            fontSize: 50,
                          ),
                        ),
                      ),
                      const SizedBox(height: 18),
                      Wrap(
                        alignment: WrapAlignment.center,
                        spacing: 16,
                        runSpacing: 16,
                        children: [
                          for (final (i, b) in widget.badges.indexed)
                            _popIn(
                              ((now - 0.3 - i * _perBadge) / 0.5).clamp(
                                0.0,
                                1.0,
                              ),
                              b,
                              big: count <= 2,
                            ),
                        ],
                      ),
                      const SizedBox(height: 24),
                      Opacity(
                        opacity: buttonIn,
                        child: IgnorePointer(
                          ignoring: buttonIn < 1,
                          child: ChunkyButton(
                            label: 'Yay!',
                            color: Palette.pine,
                            onPressed: widget.onDone,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _popIn(double t, EarnedBadge b, {required bool big}) {
    final size = big ? 130.0 : 92.0;
    return SizedBox(
      width: size + 30,
      child: Opacity(
        opacity: t > 0 ? 1 : 0,
        child: Column(
          children: [
            Stack(
              alignment: Alignment.center,
              clipBehavior: Clip.none,
              children: [
                // A burst of sparkles as the badge pops in.
                if (t > 0 && t < 1)
                  IgnorePointer(
                    child: CustomPaint(
                      size: Size.square(size),
                      painter: _SparkleBurst(t, b.badge.color),
                    ),
                  ),
                Transform.scale(
                  scale: Curves.elasticOut.transform(t),
                  child: Transform.rotate(
                    angle: (1 - t) * -0.5,
                    child: BadgeMedal(
                      badge: b.badge,
                      level: b.level,
                      size: size,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              b.badge.nameAt(b.level),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: big ? 22 : 17,
                fontWeight: FontWeight.w900,
                color: Palette.snowHighlight,
                height: 1.1,
                shadows: const [
                  Shadow(color: Palette.ink, offset: Offset(0, 2)),
                ],
              ),
            ),
            Text(
              b.badge.hint(b.badge.goals[b.level - 1]),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: big ? 15 : 13,
                fontWeight: FontWeight.w700,
                color: Palette.snowHighlight,
                height: 1.15,
              ),
            ),
            if (b.badge.tipAt(b.level) case final tip?)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  tip,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: big ? 15 : 13,
                    fontWeight: FontWeight.w900,
                    color: Palette.yellow,
                    height: 1.15,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Golden rays turning slowly behind the revealed character.
class _SunbeamPainter extends CustomPainter {
  _SunbeamPainter(this.turn);

  final double turn;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.longestSide;
    const beams = 14;
    final paint = Paint()
      ..shader = RadialGradient(
        colors: [
          Palette.yellow.withValues(alpha: 0.55),
          Palette.yellow.withValues(alpha: 0),
        ],
      ).createShader(Rect.fromCircle(center: c, radius: r * 0.6));
    for (var i = 0; i < beams; i++) {
      final a = turn * pi * 2 + i * pi * 2 / beams;
      final path = Path()
        ..moveTo(c.dx, c.dy)
        ..lineTo(c.dx + cos(a - 0.1) * r, c.dy + sin(a - 0.1) * r)
        ..lineTo(c.dx + cos(a + 0.1) * r, c.dy + sin(a + 0.1) * r)
        ..close();
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _SunbeamPainter old) => old.turn != turn;
}

/// After a perfect run: how the bonus word went. Cheerful either way.
class _BonusRibbon extends StatelessWidget {
  const _BonusRibbon({required this.right});

  final bool right;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('bonusRibbon'),
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
      decoration: BoxDecoration(
        color: right ? null : Palette.snowHighlight,
        gradient: right
            ? const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0xFFFFE07A), Color(0xFFFFB020)],
              )
            : null,
        borderRadius: BorderRadius.circular(30),
        border: Border.all(color: Palette.ink, width: 3),
        boxShadow: right
            ? const [BoxShadow(color: Palette.ink, offset: Offset(0, 4))]
            : null,
      ),
      child: Text(
        right
            ? '🏆 CHAMPION! Perfect run + bonus word!'
            : 'Perfect run! Bonus word next time!',
        textAlign: TextAlign.center,
        style: const TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w900,
          color: Palette.ink,
        ),
      ),
    );
  }
}

/// Sparkles flying out from a badge as it pops in, at [t] (0–1).
class _SparkleBurst extends CustomPainter {
  _SparkleBurst(this.t, this.color);

  final double t;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final out = Curves.easeOutCubic.transform(t);
    final fade = (1 - t).clamp(0.0, 1.0);
    const count = 14;
    for (var i = 0; i < count; i++) {
      final a = i * 2 * pi / count + (i.isEven ? 0 : 0.2);
      final reach = size.width * (i.isEven ? 0.95 : 0.75) * out;
      final p = c + Offset(cos(a), sin(a)) * reach;
      final r = size.width * (i.isEven ? 0.07 : 0.05) * (0.4 + fade);
      final tint = i % 3 == 0
          ? Palette.yellow
          : i % 3 == 1
          ? Colors.white
          : color;
      final paint = Paint()
        ..color = tint.withValues(alpha: fade)
        ..strokeWidth = r * 0.45
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(p - Offset(r, 0), p + Offset(r, 0), paint);
      canvas.drawLine(p - Offset(0, r), p + Offset(0, r), paint);
      canvas.drawCircle(p, r * 0.35, paint);
    }
  }

  @override
  bool shouldRepaint(_SparkleBurst old) => old.t != t;
}
