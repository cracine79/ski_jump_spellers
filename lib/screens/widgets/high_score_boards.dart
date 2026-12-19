import 'package:material_ui/material_ui.dart';

import '../../data/characters.dart';
import '../../game/theme.dart';
import '../../logic/badges.dart';
import '../../logic/high_scores.dart';
import '../../services/sound_effects.dart';
import 'character_picture.dart';
import 'storybook.dart';

/// The three high score boards (Short, Medium, Long), side by side to
/// swipe between, with arrows and dots under them for anyone who doesn't
/// know to swipe.
class HighScoreBoards extends StatefulWidget {
  const HighScoreBoards({
    super.key,
    required this.scores,
    this.startOn = ScoreBoard.medium,
  });

  final List<HighScore> scores;

  /// The board shown first.
  final ScoreBoard startOn;

  @override
  State<HighScoreBoards> createState() => _HighScoreBoardsState();
}

class _HighScoreBoardsState extends State<HighScoreBoards> {
  late int _page = widget.startOn.index;
  late final PageController _pages = PageController(initialPage: _page);

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _go(int page) {
    MenuSounds.tap();
    _pages.animateToPage(
      page,
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeOutCubic,
    );
  }

  /// An arrow to the board at [page]; faded out with no board there.
  Widget _arrow(IconData icon, String label, int? page) {
    return Opacity(
      opacity: page == null ? 0.3 : 1,
      child: IgnorePointer(
        ignoring: page == null,
        child: RoundChunkyButton(
          icon: icon,
          label: label,
          size: 52,
          onPressed: () => _go(page ?? _page),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    const boards = ScoreBoard.values;
    return Column(
      children: [
        Expanded(
          child: PageView(
            controller: _pages,
            onPageChanged: (p) => setState(() => _page = p),
            children: [
              for (final b in boards)
                _Board(board: b, scores: HighScores.top(widget.scores, b)),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _arrow(
                Icons.chevron_left_rounded,
                'Shorter courses',
                _page > 0 ? _page - 1 : null,
              ),
              const SizedBox(width: 18),
              for (var i = 0; i < boards.length; i++)
                AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  margin: const EdgeInsets.symmetric(horizontal: 5),
                  width: i == _page ? 28 : 14,
                  height: 14,
                  decoration: BoxDecoration(
                    color: i == _page
                        ? const Color(0xFFFFC928)
                        : Palette.snowHighlight,
                    borderRadius: BorderRadius.circular(7),
                    border: Border.all(color: Palette.ink, width: 2.5),
                  ),
                ),
              const SizedBox(width: 18),
              _arrow(
                Icons.chevron_right_rounded,
                'Longer courses',
                _page < boards.length - 1 ? _page + 1 : null,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// One board: its name and word range, then 5 places, best first. Empty
/// places say "Your score here!".
class _Board extends StatelessWidget {
  const _Board({required this.board, required this.scores});

  final ScoreBoard board;
  final List<HighScore> scores;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Container(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 14),
            decoration: BoxDecoration(
              color: Palette.snowHighlight.withValues(alpha: 0.9),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: Palette.ink, width: 3),
              boxShadow: const [
                BoxShadow(color: Palette.ink, offset: Offset(0, 5)),
              ],
            ),
            child: Column(
              children: [
                OutlinedTitle(
                  board.title.toUpperCase(),
                  fill: Palette.yellow,
                  fontSize: 34,
                ),
                Text(
                  board.wordsText,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: Palette.ink,
                  ),
                ),
                const SizedBox(height: 10),
                for (var i = 0; i < HighScores.places; i++)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    child: i < scores.length
                        ? _ScoreRow(place: i + 1, score: scores[i])
                        : _EmptyRow(place: i + 1),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A round place number: gold, silver and bronze for the top three.
class _PlaceBadge extends StatelessWidget {
  const _PlaceBadge({required this.place, this.faded = false});

  final int place;
  final bool faded;

  @override
  Widget build(BuildContext context) {
    final color = faded
        ? TierColors.locked
        : place <= 3
        ? TierColors.forLevel(4 - place, 3)
        : Palette.skyLight;
    return Container(
      width: 42,
      height: 42,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color.lerp(color, Colors.white, 0.4)!, color],
        ),
        border: Border.all(color: Palette.ink, width: 3),
      ),
      child: OutlinedTitle('$place', fill: Palette.snowHighlight, fontSize: 22),
    );
  }
}

const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

class _ScoreRow extends StatelessWidget {
  const _ScoreRow({required this.place, required this.score});

  final int place;
  final HighScore score;

  @override
  Widget build(BuildContext context) {
    final skier = characterById(score.characterId);
    final date = '${_months[score.date.month - 1]} ${score.date.day}';
    return Semantics(
      label:
          'Number $place: '
          '${score.initials.isEmpty ? '' : '${score.initials}, '}'
          '${score.score} points, ${skier.name}, '
          '${score.words} words, $date',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.fromLTRB(8, 6, 12, 6),
        decoration: BoxDecoration(
          color: place == 1 ? const Color(0xFFFFF1B8) : Palette.snowHighlight,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: Palette.ink, width: 2.5),
        ),
        child: Row(
          children: [
            _PlaceBadge(place: place),
            const SizedBox(width: 8),
            CharacterPicture(character: skier, size: 46),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Row(
                      children: [
                        // The player's initials, arcade style.
                        if (score.initials.isNotEmpty) ...[
                          Text(
                            score.initials,
                            style: const TextStyle(
                              fontFamily: 'Fredoka',
                              fontSize: 26,
                              fontWeight: FontWeight.w700,
                              color: Palette.ink,
                              letterSpacing: 2,
                            ),
                          ),
                          const SizedBox(width: 10),
                        ],
                        OutlinedTitle(
                          '${score.score}',
                          fill: place == 1 ? Palette.yellow : Palette.orange,
                          fontSize: 28,
                        ),
                      ],
                    ),
                  ),
                  Text(
                    '${score.words} words · $date',
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: Palette.inkSoft,
                    ),
                  ),
                ],
              ),
            ),
            for (var i = 0; i < 3; i++)
              Icon(
                Icons.star_rounded,
                size: 20,
                color: i < score.stars
                    ? Palette.yellow
                    : Palette.ink.withValues(alpha: 0.15),
                shadows: i < score.stars
                    ? const [Shadow(color: Palette.ink, offset: Offset(0, 1.5))]
                    : null,
              ),
          ],
        ),
      ),
    );
  }
}

class _EmptyRow extends StatelessWidget {
  const _EmptyRow({required this.place});

  final int place;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 62,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: Palette.ink.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: Palette.ink.withValues(alpha: 0.25),
          width: 2,
        ),
      ),
      child: Row(
        children: [
          _PlaceBadge(place: place, faded: true),
          const SizedBox(width: 12),
          const Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                'Your score here!',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: Palette.inkSoft,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
