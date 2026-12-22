import 'package:material_ui/material_ui.dart';

import '../data/word_categories.dart';
import '../game/theme.dart';
import '../game/word_manager.dart';
import '../logic/app_settings.dart';
import '../logic/word_choice.dart';
import '../logic/word_lists.dart';
import '../models/spelling_word.dart';
import '../models/word_list.dart';
import 'word_lists_screen.dart';
import 'widgets/storybook.dart';

// Picking which words to play.
//
//   WordPickerScreen  grade tabs; "Mix it up" and each category of that
//                     grade, with how many words are mastered; then the
//                     spelling lists grown-ups typed in
//   GradeScreen       "What grade are you in?", asked on the first launch

/// The sky background, back button and big title, like the other screens.
class _SkyPage extends StatelessWidget {
  const _SkyPage({required this.title, required this.child});

  final String title;
  final Widget child;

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
                    onPressed: () => Navigator.of(context).maybePop(),
                  ),
                ),
              ),
              FittedBox(
                child: OutlinedTitle(
                  title,
                  fill: Palette.snowHighlight,
                  fontSize: 44,
                ),
              ),
              const SizedBox(height: 10),
              Expanded(child: child),
            ],
          ),
        ),
      ),
    );
  }
}

/// Pick the words to play: a grade's words mixed up, one category, or a
/// spelling list a grown-up typed in. Tapping one plays it and goes back.
class WordPickerScreen extends StatefulWidget {
  const WordPickerScreen({super.key, this.statsStore});

  /// Where the player's results are read from (tests pass their own).
  final WordStatsStore? statsStore;

  @override
  State<WordPickerScreen> createState() => _WordPickerScreenState();
}

class _WordPickerScreenState extends State<WordPickerScreen> {
  late final WordStatsStore _store =
      widget.statsStore ?? DeviceWordStatsStore();
  Map<String, WordStats> _stats = {};

  /// The tab shown: a grade (1–4), or [_mine] for the player's own lists.
  /// It starts on what's being played, else the player's grade, else 2nd.
  late int _grade = WordLists.active != null
      ? _mine
      : WordChoice.gradeOf(WordLists.activeId.value) ??
            (AppSettings.grade.value == 0 ? 2 : AppSettings.grade.value);

  /// The "Mine" tab.
  static const _mine = 0;

  @override
  void initState() {
    super.initState();
    WordLists.revision.addListener(_loadStats);
    _loadStats();
  }

  @override
  void dispose() {
    WordLists.revision.removeListener(_loadStats);
    super.dispose();
  }

  Future<void> _loadStats() async {
    final stats = await _store.load();
    if (mounted) setState(() => _stats = stats);
  }

  Future<void> _play(String id) async {
    await WordLists.setActive(id);
    if (mounted) Navigator.of(context).maybePop();
  }

  Future<void> _openGrownUps() async {
    if (!await showParentGate(context) || !mounted) return;
    await Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const WordListsScreen()));
  }

  int _mastered(Iterable<String> words) =>
      words.where((w) => _stats[w]?.everMastered ?? false).length;

  @override
  Widget build(BuildContext context) {
    return _SkyPage(
      title: 'WORDS',
      child: ListenableBuilder(
        listenable: Listenable.merge([WordLists.lists, WordLists.activeId]),
        builder: (context, _) {
          final active = WordLists.activeId.value;
          final mix = _grade == _mine
              ? const <SpellingWord>[]
              : WordChoice.wordsForGrade(_grade);
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
            children: [
              _GradeTabs(
                grade: _grade,
                onPick: (g) => setState(() => _grade = g),
              ),
              const SizedBox(height: 14),
              if (_grade == _mine)
                ..._mineTab(active)
              else ...[
                _ChoiceCard(
                  icon: Icons.casino_rounded,
                  title: 'Mix it up',
                  about: 'All the ${WordChoice.ordinal(_grade)} grade words',
                  words: mix.length,
                  mastered: _mastered(mix.map((w) => w.word)),
                  chosen: active == WordChoice.grade(_grade),
                  onTap: () => _play(WordChoice.grade(_grade)),
                ),
                const SizedBox(height: 10),
                for (final c in WordChoice.categoriesFor(_grade)) ...[
                  _categoryCard(c, active),
                  const SizedBox(height: 10),
                ],
              ],
            ],
          );
        },
      ),
    );
  }

  /// The player's own lists (from school), to play; making or changing
  /// one is for grown-ups, behind the parent gate.
  List<Widget> _mineTab(String active) {
    final lists = WordLists.lists.value;
    return [
      if (lists.isEmpty)
        const Padding(
          padding: EdgeInsets.fromLTRB(8, 8, 8, 18),
          child: Text(
            'No lists yet. A grown-up can type in this week\'s spelling '
            'words from school.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: Palette.ink,
            ),
          ),
        ),
      for (final list in lists) ...[
        _listCard(list, active),
        const SizedBox(height: 10),
      ],
      const SizedBox(height: 6),
      _GrownUpsButton(onTap: _openGrownUps),
    ];
  }

  Widget _categoryCard(WordCategory c, String active) {
    final words = WordChoice.wordsIn(c);
    return _ChoiceCard(
      icon: Icons.auto_stories_rounded,
      title: c.name,
      about: c.about,
      words: words.length,
      mastered: _mastered(words.map((w) => w.word)),
      chosen: active == WordChoice.category(c),
      onTap: () => _play(WordChoice.category(c)),
    );
  }

  Widget _listCard(WordList list, String active) {
    return _ChoiceCard(
      icon: Icons.edit_note_rounded,
      title: list.name,
      about: 'Typed in by a grown-up',
      words: list.words.length,
      mastered: _mastered(list.words.map((w) => w.word)),
      chosen: active == list.id,
      onTap: () => _play(list.id),
    );
  }
}

/// 1st, 2nd, 3rd and 4th grade, and the player's own lists ("Mine"), as
/// five big tabs.
class _GradeTabs extends StatelessWidget {
  const _GradeTabs({required this.grade, required this.onPick});

  final int grade;
  final ValueChanged<int> onPick;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (final g in const [1, 2, 3, 4, _WordPickerScreenState._mine]) ...[
          if (g != 1) const SizedBox(width: 6),
          Expanded(
            child: Semantics(
              button: true,
              selected: g == grade,
              label: g == _WordPickerScreenState._mine
                  ? 'My own lists'
                  : '${WordChoice.ordinal(g)} grade',
              excludeSemantics: true,
              child: GestureDetector(
                onTap: () => onPick(g),
                child: Container(
                  height: 52,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: g == grade ? Palette.yellow : Palette.snowHighlight,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: Palette.ink,
                      width: g == grade ? 4 : 3,
                    ),
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: g == _WordPickerScreenState._mine
                        ? const Row(
                            children: [
                              Icon(
                                Icons.edit_rounded,
                                size: 18,
                                color: Palette.ink,
                              ),
                              SizedBox(width: 2),
                              Text('Mine', style: _tabStyle),
                            ],
                          )
                        : Text(WordChoice.ordinal(g), style: _tabStyle),
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

const _tabStyle = TextStyle(
  fontSize: 22,
  fontWeight: FontWeight.w900,
  color: Palette.ink,
);

/// One thing to play: its name, what it practises, and how many of its
/// words are mastered. Yellow with a check when it's being played; faded
/// ("Coming soon") when it has no words yet.
class _ChoiceCard extends StatelessWidget {
  const _ChoiceCard({
    required this.icon,
    required this.title,
    required this.about,
    required this.words,
    required this.mastered,
    required this.chosen,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String about;
  final int words;
  final int mastered;
  final bool chosen;
  final VoidCallback onTap;

  bool get _ready => words >= WordChoice.minWords;
  bool get _done => _ready && mastered >= words;

  String get _progress {
    if (!_ready) return 'Coming soon';
    if (_done) return 'All $words mastered!';
    return '$mastered of $words mastered';
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: _ready,
      selected: chosen,
      label: '$title${chosen ? ', playing' : ''}. $about. $_progress',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: _ready ? onTap : null,
        child: Opacity(
          opacity: _ready ? 1 : 0.55,
          child: Container(
            padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
            decoration: BoxDecoration(
              color: chosen ? Palette.yellow : Palette.snowHighlight,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: Palette.ink, width: chosen ? 5 : 3),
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
                        about,
                        style: const TextStyle(
                          fontSize: 14,
                          color: Palette.inkSoft,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _progress,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: _done ? Palette.pineDark : Palette.ink,
                        ),
                      ),
                    ],
                  ),
                ),
                if (_done)
                  const Icon(
                    Icons.workspace_premium_rounded,
                    color: Palette.orange,
                    size: 34,
                  )
                else if (chosen)
                  const Icon(
                    Icons.check_circle_rounded,
                    color: Palette.pine,
                    size: 34,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Into the grown-ups' screen, to type in a spelling list from school.
class _GrownUpsButton extends StatelessWidget {
  const _GrownUpsButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      style: OutlinedButton.styleFrom(
        backgroundColor: Palette.snowHighlight.withValues(alpha: 0.8),
        foregroundColor: Palette.ink,
        side: const BorderSide(color: Palette.ink, width: 2),
        padding: const EdgeInsets.symmetric(vertical: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
      ),
      icon: const Icon(Icons.lock_rounded),
      label: const Text('Grown-ups: add or change lists'),
      onPressed: onTap,
    );
  }
}
