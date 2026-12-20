import 'package:material_ui/material_ui.dart';

import '../game/theme.dart';
import '../game/debug_tweaks.dart';
import '../logic/badges.dart';
import '../logic/high_scores.dart';
import '../game/word_manager.dart';
import '../logic/word_lists.dart';
import '../services/sound_effects.dart';
import 'widgets/badge_medal.dart';
import 'game_screen.dart';
import 'widgets/high_score_boards.dart';
import 'widgets/my_words.dart';
import 'widgets/storybook.dart';

/// Which tab the Trophies screen opens on.
enum TrophiesTab { myWords, badges, highScores }

/// Up to three tabs: My Words (only with a spelling list), Badges and
/// High Scores. With a list it opens on My Words, which matters most in
/// the week before a test; otherwise on Badges.
///
/// My Words: the list's progress (see [MyWordsPanel]), with a Practice
/// button that starts a run.
///
/// Badges: every badge, earned or not, on three shelves (Skiing,
/// Spelling and Collecting). Ones not earned yet are grey with a hint
/// under them ("Jump 50 ft"), so players know what to go for. Tap one to
/// see all its levels.
///
/// High Scores: the top 5 runs on three boards to swipe between (Short,
/// Medium and Long courses). It opens on the board for the number of
/// words picked in Settings.
class TrophiesScreen extends StatefulWidget {
  const TrophiesScreen({
    super.key,
    this.badgeStore,
    this.highScoreStore,
    this.initialTab,
    this.statsStore,
  });

  /// Where the badges and high scores are kept. Left out, the device.
  final BadgeStore? badgeStore;
  final HighScoreStore? highScoreStore;

  /// Left out: My Words with a spelling list, Badges without.
  final TrophiesTab? initialTab;

  /// Where the player's word results are read (tests pass their own).
  final WordStatsStore? statsStore;

  @override
  State<TrophiesScreen> createState() => _TrophiesScreenState();
}

class _TrophiesScreenState extends State<TrophiesScreen> {
  late TrophiesTab _tab =
      widget.initialTab ??
      (WordLists.active != null ? TrophiesTab.myWords : TrophiesTab.badges);
  late final Future<Map<String, int>> _levels =
      (widget.badgeStore ?? DeviceBadgeStore()).levels();
  late final Future<List<HighScore>> _scores =
      (widget.highScoreStore ?? DeviceHighScoreStore()).load();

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
                child: Row(
                  children: [
                    IconButton(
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
                    const Spacer(),
                    if (_tab == TrophiesTab.badges)
                      FutureBuilder<Map<String, int>>(
                        future: _levels,
                        builder: (context, snapshot) =>
                            _badgeCount(snapshot.data ?? const {}),
                      ),
                  ],
                ),
              ),
              const FittedBox(
                child: OutlinedTitle(
                  'TROPHIES',
                  fill: Palette.snowHighlight,
                  fontSize: 44,
                ),
              ),
              const SizedBox(height: 6),
              ListenableBuilder(
                listenable: WordLists.activeId,
                builder: (context, _) => _TabSwitch(
                  tab: _tab,
                  withMyWords: WordLists.active != null,
                  onChanged: (tab) {
                    if (tab == _tab) return;
                    MenuSounds.tap();
                    setState(() => _tab = tab);
                  },
                ),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: _tab == TrophiesTab.myWords
                    ? _myWords()
                    : _tab == TrophiesTab.badges
                    ? FutureBuilder<Map<String, int>>(
                        future: _levels,
                        builder: (context, snapshot) =>
                            _badges(snapshot.data ?? const {}),
                      )
                    : FutureBuilder<List<HighScore>>(
                        future: _scores,
                        builder: (context, snapshot) => HighScoreBoards(
                          scores: snapshot.data ?? const [],
                          startOn: ScoreBoard.forWords(
                            DebugTweaks.wordsPerCourse.value,
                          ),
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _myWords() {
    return ListProgressLoader(
      statsStore: widget.statsStore,
      builder: (context, progress) {
        if (progress == null) {
          return const Center(
            child: CircularProgressIndicator(color: Colors.white),
          );
        }
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: MyWordsPanel(
                progress: progress,
                // Home stays underneath: back from the run goes home.
                onPractice: () => Navigator.of(context).pushReplacement(
                  MaterialPageRoute(builder: (_) => const GameScreen()),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  /// "4 / 11", with a medal.
  Widget _badgeCount(Map<String, int> levels) {
    final earned = allBadges.where((b) => (levels[b.id] ?? 0) > 0).length;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(
          Icons.military_tech_rounded,
          color: Palette.yellow,
          size: 36,
          shadows: [Shadow(color: Palette.ink, offset: Offset(0, 2))],
        ),
        const SizedBox(width: 4),
        OutlinedTitle(
          '$earned / ${allBadges.length}',
          fill: Palette.yellow,
          fontSize: 30,
        ),
      ],
    );
  }

  Widget _badges(Map<String, int> levels) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      children: [
        const Padding(
          padding: EdgeInsets.only(bottom: 8),
          child: Text(
            'Tap a badge to see how to earn it!',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: Palette.ink,
            ),
          ),
        ),
        for (final group in BadgeGroup.values)
          _Shelf(group: group, levels: levels),
      ],
    );
  }
}

/// Two chunky pills: Badges and High Scores. The picked one is gold.
class _TabSwitch extends StatelessWidget {
  const _TabSwitch({
    required this.tab,
    required this.onChanged,
    required this.withMyWords,
  });

  final TrophiesTab tab;
  final bool withMyWords;
  final ValueChanged<TrophiesTab> onChanged;

  @override
  Widget build(BuildContext context) {
    Widget pill(TrophiesTab t, IconData icon, String label) {
      final on = t == tab;
      return Expanded(
        child: Semantics(
          button: true,
          selected: on,
          label: label,
          excludeSemantics: true,
          child: GestureDetector(
            onTap: () => onChanged(t),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              height: 48,
              decoration: BoxDecoration(
                color: on ? const Color(0xFFFFC928) : Colors.transparent,
                borderRadius: BorderRadius.circular(24),
                border: on
                    ? Border.all(color: Palette.ink, width: 3)
                    : Border.all(color: Colors.transparent, width: 3),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    icon,
                    size: 24,
                    color: on ? Palette.ink : Palette.inkSoft,
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        label,
                        style: TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w900,
                          color: on ? Palette.ink : Palette.inkSoft,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 420),
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 16),
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: Palette.snowHighlight,
          borderRadius: BorderRadius.circular(30),
          border: Border.all(color: Palette.ink, width: 3),
          boxShadow: const [
            BoxShadow(color: Palette.ink, offset: Offset(0, 4)),
          ],
        ),
        child: Row(
          children: [
            if (withMyWords)
              pill(TrophiesTab.myWords, Icons.flag_rounded, 'My Words'),
            pill(TrophiesTab.badges, Icons.military_tech_rounded, 'Badges'),
            pill(
              TrophiesTab.highScores,
              Icons.emoji_events_rounded,
              'High Scores',
            ),
          ],
        ),
      ),
    );
  }
}

/// One group of badges on a white card, under its name.
class _Shelf extends StatelessWidget {
  const _Shelf({required this.group, required this.levels});

  final BadgeGroup group;
  final Map<String, int> levels;

  @override
  Widget build(BuildContext context) {
    final badges = allBadges.where((b) => b.group == group);
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Container(
            padding: const EdgeInsets.fromLTRB(8, 10, 8, 14),
            decoration: BoxDecoration(
              color: Palette.snowHighlight.withValues(alpha: 0.85),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: Palette.ink, width: 3),
              boxShadow: const [
                BoxShadow(color: Palette.ink, offset: Offset(0, 5)),
              ],
            ),
            child: Column(
              children: [
                OutlinedTitle(
                  group.title.toUpperCase(),
                  fill: Palette.yellow,
                  fontSize: 28,
                ),
                const SizedBox(height: 8),
                LayoutBuilder(
                  builder: (context, box) {
                    // Two across on a narrow phone, more on wider screens.
                    final across = (box.maxWidth / 150).floor().clamp(2, 4);
                    final width = box.maxWidth / across;
                    return Wrap(
                      alignment: WrapAlignment.center,
                      runSpacing: 14,
                      children: [
                        for (final b in badges)
                          SizedBox(
                            width: width,
                            child: _BadgeTile(
                              badge: b,
                              level: levels[b.id] ?? 0,
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A badge with its name and what to do next, or once it's maxed out,
/// what was done to finish it (ticked, in green).
class _BadgeTile extends StatelessWidget {
  const _BadgeTile({required this.badge, required this.level});

  final GameBadge badge;
  final int level;

  @override
  Widget build(BuildContext context) {
    final next = badge.hiddenAt(level)
        ? badge.shownHint(0, level)
        : badge.nextHint(level);
    return InkResponse(
      onTap: () {
        MenuSounds.tap();
        showBadgeDetails(context, badge: badge, level: level);
      },
      radius: 70,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Column(
          children: [
            BadgeMedal(badge: badge, level: level, size: 78),
            const SizedBox(height: 4),
            Text(
              badge.shownName(level),
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w900,
                color: Palette.ink,
                height: 1.1,
              ),
            ),
            Text(
              next == null
                  ? '✓ ${badge.hint(badge.goals.last)}'
                  : (level == 0 ? next : 'Next: $next') +
                        switch (badge.tipAt(level)) {
                          final tip? => ' $tip',
                          null => '',
                        },
              textAlign: TextAlign.center,
              maxLines: 3,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: next == null ? Palette.pine : Palette.inkSoft,
                height: 1.15,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A popup for one badge: big, with its name and every level, ticked
/// off once reached.
Future<void> showBadgeDetails(
  BuildContext context, {
  required GameBadge badge,
  required int level,
}) {
  return showDialog<void>(
    context: context,
    builder: (context) => Dialog(
      backgroundColor: Palette.snowHighlight,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(28),
        side: const BorderSide(color: Palette.ink, width: 4),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 22, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            BadgeMedal(badge: badge, level: level, size: 120),
            const SizedBox(height: 10),
            FittedBox(
              child: OutlinedTitle(
                badge.shownName(level),
                fill: level > 0 ? Palette.yellow : Palette.snowHighlight,
                fontSize: 34,
              ),
            ),
            const SizedBox(height: 10),
            for (var i = 0; i < badge.levels; i++)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(
                  children: [
                    Icon(
                      i < level
                          ? Icons.check_circle_rounded
                          : Icons.radio_button_unchecked_rounded,
                      color: i < level ? Palette.pine : Palette.inkSoft,
                      size: 26,
                    ),
                    const SizedBox(width: 8),
                    if (badge.tiered) ...[
                      Icon(
                        Icons.star_rounded,
                        size: 24,
                        color: TierColors.forLevel(i + 1, 3),
                        shadows: const [
                          Shadow(color: Palette.ink, offset: Offset(0, 1.5)),
                        ],
                      ),
                      const SizedBox(width: 6),
                    ],
                    Expanded(
                      child: Text(
                        badge.tiered
                            ? '${GameBadge.tierName(i + 1)}: '
                                  '${badge.shownHint(badge.goals[i], level)}'
                            : badge.shownHint(badge.goals[i], level),
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: Palette.ink,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            if (badge.tipAt(level) case final tip?)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  tip,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w900,
                    color: Palette.pine,
                  ),
                ),
              ),
            const SizedBox(height: 14),
            ChunkyButton(
              label: 'OK',
              color: Palette.pine,
              width: 140,
              height: 56,
              fontSize: 26,
              onPressed: () => Navigator.of(context).pop(),
            ),
          ],
        ),
      ),
    ),
  );
}
