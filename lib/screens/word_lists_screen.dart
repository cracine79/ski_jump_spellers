import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../data/sample_words.dart';
import '../game/theme.dart';
import '../game/word_manager.dart';
import '../logic/puzzle_maker.dart';
import '../logic/word_lists.dart';
import '../models/spelling_word.dart';
import '../models/word_list.dart';
import 'widgets/storybook.dart';

// The grown-ups' part of the app: spelling lists typed in from school.
//
//   showParentGate   a sum only a grown-up can answer, before going in
//   WordListsScreen  every list: pick the one to play, edit, or add one
//   EditListScreen   a list's name, test day and words, with a preview of
//                    each word's jump

/// Asks a multiplication question (like 7 × 6) before letting someone
/// into the grown-ups' screens. True if they answered it.
Future<bool> showParentGate(BuildContext context, {Random? random}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (_) => _ParentGate(random: random ?? Random()),
  );
  return ok ?? false;
}

class _ParentGate extends StatefulWidget {
  const _ParentGate({required this.random});

  final Random random;

  @override
  State<_ParentGate> createState() => _ParentGateState();
}

class _ParentGateState extends State<_ParentGate> {
  final _answer = TextEditingController();
  late int _a, _b;
  bool _wrong = false;

  @override
  void initState() {
    super.initState();
    _newSum();
  }

  void _newSum() {
    _a = 3 + widget.random.nextInt(7); // 3 to 9.
    _b = 3 + widget.random.nextInt(7);
  }

  void _check() {
    if (int.tryParse(_answer.text.trim()) == _a * _b) {
      Navigator.of(context).pop(true);
      return;
    }
    setState(() {
      _wrong = true;
      _answer.clear();
      _newSum();
    });
  }

  @override
  void dispose() {
    _answer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: Palette.snowHighlight,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: const BorderSide(color: Palette.ink, width: 3),
      ),
      title: const Text(
        'Grown-ups only',
        style: TextStyle(fontWeight: FontWeight.w900, color: Palette.ink),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'To change spelling lists, answer:  $_a × $_b = ?',
            style: const TextStyle(fontSize: 17, color: Palette.ink),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('parentGateAnswer'),
            controller: _answer,
            autofocus: true,
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _check(),
            decoration: InputDecoration(
              border: const OutlineInputBorder(),
              hintText: 'Answer',
              errorText: _wrong ? 'Not quite. Try this one.' : null,
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: Palette.skyDeep),
          onPressed: _check,
          child: const Text('OK'),
        ),
      ],
    );
  }
}

/// The sky background, back button and big title every grown-ups' screen
/// has.
class _ParentPage extends StatelessWidget {
  const _ParentPage({
    required this.title,
    required this.child,
    this.actions = const [],
    this.bottom,
  });

  final String title;
  final Widget child;
  final List<Widget> actions;

  /// Stays at the bottom of the screen (like a Save button).
  final Widget? bottom;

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
                      style: _roundButton,
                      icon: const Icon(Icons.arrow_back_rounded),
                      tooltip: 'Back',
                      onPressed: () => Navigator.of(context).maybePop(),
                    ),
                    const Spacer(),
                    ...actions,
                  ],
                ),
              ),
              FittedBox(
                child: OutlinedTitle(
                  title,
                  fill: Palette.snowHighlight,
                  fontSize: 40,
                ),
              ),
              const SizedBox(height: 12),
              Expanded(child: child),
              ?bottom,
            ],
          ),
        ),
      ),
    );
  }
}

final ButtonStyle _roundButton = IconButton.styleFrom(
  backgroundColor: Palette.snowHighlight,
  foregroundColor: Palette.ink,
  side: const BorderSide(color: Palette.ink, width: 3),
);

/// A white rounded card with an ink outline.
class _Card extends StatelessWidget {
  const _Card({required this.child, this.selected = false});

  final Widget child;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
      decoration: BoxDecoration(
        color: selected ? const Color(0xFFE6F8EE) : Palette.snowHighlight,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: selected ? Palette.pineDark : Palette.ink,
          width: selected ? 4 : 3,
        ),
      ),
      child: child,
    );
  }
}

const TextStyle _titleStyle = TextStyle(
  fontSize: 19,
  fontWeight: FontWeight.w900,
  color: Palette.ink,
);
const TextStyle _softStyle = TextStyle(fontSize: 14, color: Palette.inkSoft);

/// Every spelling list. Tap one to play it; the pencil edits it.
class WordListsScreen extends StatefulWidget {
  const WordListsScreen({super.key, this.statsStore});

  /// Where the player's results are read from (tests pass their own).
  final WordStatsStore? statsStore;

  @override
  State<WordListsScreen> createState() => _WordListsScreenState();
}

class _WordListsScreenState extends State<WordListsScreen> {
  late final WordStatsStore _store =
      widget.statsStore ?? DeviceWordStatsStore();
  Map<String, WordStats> _stats = {};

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

  Future<void> _edit([WordList? list]) async {
    final saved = await Navigator.of(context).push<WordList>(
      MaterialPageRoute(builder: (_) => EditListScreen(list: list)),
    );
    if (saved == null || !mounted) return;
    if (list == null) {
      // A new list is almost always this week's: play it straight away.
      await WordLists.setActive(saved.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('"${saved.name}" is ready to play!')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return _ParentPage(
      title: 'SPELLING LISTS',
      bottom: Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
        child: SizedBox(
          width: double.infinity,
          height: 56,
          child: FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: Palette.pineDark,
              textStyle: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w900,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(28),
                side: const BorderSide(color: Palette.ink, width: 3),
              ),
            ),
            icon: const Icon(Icons.add_rounded, size: 28),
            label: const Text('New list'),
            onPressed: () => _edit(),
          ),
        ),
      ),
      child: ListenableBuilder(
        listenable: Listenable.merge([WordLists.lists, WordLists.activeId]),
        builder: (context, _) {
          final lists = WordLists.lists.value;
          return ListView(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            children: [
              const Padding(
                padding: EdgeInsets.only(bottom: 14),
                child: Text(
                  'Type in your child\'s spelling words and the game turns '
                  'them into jumps. Tap a list to play it.',
                  style: TextStyle(
                    fontSize: 16,
                    color: Palette.ink,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              for (final list in lists) ...[
                _listCard(list),
                const SizedBox(height: 12),
              ],
              _builtInCard(),
              const SizedBox(height: 12),
            ],
          );
        },
      ),
    );
  }

  Widget _listCard(WordList list) {
    final progress = ListProgress(list, _stats);
    final active = WordLists.activeId.value == list.id;
    final details = [progress.masteredText, ?progress.testText].join(' · ');
    return Semantics(
      selected: active,
      child: GestureDetector(
        onTap: () => WordLists.setActive(list.id),
        child: _Card(
          selected: active,
          child: Row(
            children: [
              Icon(
                active
                    ? Icons.check_circle_rounded
                    : Icons.radio_button_unchecked_rounded,
                color: active ? Palette.pineDark : Palette.inkSoft,
                size: 30,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(list.name, style: _titleStyle),
                    Text(details, style: _softStyle),
                    if (active)
                      const Text(
                        'Playing this list',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: Palette.pineDark,
                        ),
                      ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Edit ${list.name}',
                icon: const Icon(Icons.edit_rounded),
                color: Palette.skyDeep,
                iconSize: 28,
                onPressed: () => _edit(list),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _builtInCard() {
    final active = WordLists.activeId.value.isEmpty;
    return Semantics(
      selected: active,
      child: GestureDetector(
        onTap: () => WordLists.setActive(''),
        child: _Card(
          selected: active,
          child: Row(
            children: [
              Icon(
                active
                    ? Icons.check_circle_rounded
                    : Icons.radio_button_unchecked_rounded,
                color: active ? Palette.pineDark : Palette.inkSoft,
                size: 30,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Built-in words', style: _titleStyle),
                    Text(
                      '${sampleWords.length} words that come with the game',
                      style: _softStyle,
                    ),
                    if (active)
                      const Text(
                        'Playing these words',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: Palette.pineDark,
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

/// Make a new list, or change one: its name, test day and words. Below
/// the words, a preview of each word's jump, where the grown-up can pick
/// other letters to hide and type a sentence for the voice to read.
///
/// Pops with the saved list (or nothing if they leave without saving).
class EditListScreen extends StatefulWidget {
  const EditListScreen({
    super.key,
    this.list,
    this.maker = const RulePuzzleMaker(),
  });

  /// The list to change, or null for a new one.
  final WordList? list;

  /// Makes each word's puzzle.
  final PuzzleMaker maker;

  @override
  State<EditListScreen> createState() => _EditListScreenState();
}

/// One word typed in: its puzzles, the one picked, and its sentence.
class _Draft {
  _Draft(this.word, this.puzzles, {String sentence = ''})
    : sentence = TextEditingController(text: sentence);

  final String word;
  final List<WordGame> puzzles;
  int pick = 0;
  final TextEditingController sentence;

  WordGame? get puzzle => puzzles.isEmpty ? null : puzzles[pick];
}

class _EditListScreenState extends State<EditListScreen> {
  late final TextEditingController _name;
  late final TextEditingController _words;
  DateTime? _testDate;

  /// Every word typed in so far, by word (lowercase), kept while the
  /// words are edited so a picked puzzle and sentence aren't lost.
  final Map<String, _Draft> _drafts = {};

  /// The words in the box, in order, without repeats.
  List<String> _typed = [];

  /// Why the last try to save didn't work (shown above the Save button),
  /// or null.
  String? _error;

  @override
  void initState() {
    super.initState();
    final list = widget.list;
    _name = TextEditingController(text: list?.name ?? '');
    _testDate = list?.testDate;
    for (final w in list?.words ?? const <ListWord>[]) {
      // Start from the saved puzzle, with the others to switch to.
      final others = widget.maker
          .puzzlesFor(w.word)
          .where((g) => g.display != w.game.display)
          .toList();
      _drafts[w.word.toLowerCase()] = _Draft(w.word, [
        w.game,
        ...others,
      ], sentence: w.sentence);
    }
    _words = TextEditingController(
      text: list?.words.map((w) => w.word).join('\n') ?? '',
    )..addListener(_wordsChanged);
    _typed = _parse(_words.text);
  }

  @override
  void dispose() {
    _name.dispose();
    _words.dispose();
    for (final d in _drafts.values) {
      d.sentence.dispose();
    }
    super.dispose();
  }

  /// The words in [text]: separated by new lines, commas or spaces, each
  /// only once.
  static List<String> _parse(String text) {
    final seen = <String>{};
    return [
      for (final w in text.split(RegExp(r'[\s,;]+')))
        if (w.isNotEmpty && seen.add(w.toLowerCase())) w,
    ];
  }

  void _wordsChanged() {
    final typed = _parse(_words.text);
    if (typed.join('|') != _typed.join('|')) {
      setState(() {
        _typed = typed;
        _error = null;
      });
    }
  }

  _Draft _draftFor(String word) {
    final key = word.toLowerCase();
    final old = _drafts[key];
    // (Typed again with different capitals: make it afresh.)
    if (old != null && old.word == word) return old;
    old?.sentence.dispose();
    return _drafts[key] = _Draft(word, widget.maker.puzzlesFor(word));
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final picked = await showDatePicker(
      context: context,
      initialDate: _testDate != null && !_testDate!.isBefore(today)
          ? _testDate!
          : today.add(const Duration(days: 7)),
      firstDate: today,
      lastDate: today.add(const Duration(days: 365)),
      helpText: 'Test day',
    );
    if (picked != null) setState(() => _testDate = picked);
  }

  /// What's stopping the list being saved, or null if it can be.
  String? _problem() {
    if (_name.text.trim().isEmpty) return 'Give the list a name.';
    final bad = [
      for (final w in _typed)
        if (_draftFor(w).puzzle == null) w,
    ];
    if (bad.isNotEmpty) {
      return 'Check ${bad.length == 1 ? 'this word' : 'these words'}: '
          '${bad.join(', ')}';
    }
    if (_typed.length < WordLists.minWords) {
      return 'Add at least ${WordLists.minWords} words.';
    }
    if (_typed.length > WordLists.maxWords) {
      return 'A list can have up to ${WordLists.maxWords} words.';
    }
    return null;
  }

  Future<void> _save() async {
    final problem = _problem();
    setState(() => _error = problem);
    if (problem != null) return;
    final list = WordList(
      id: widget.list?.id ?? WordLists.newId(),
      name: _name.text.trim(),
      testDate: _testDate,
      words: [
        for (final w in _typed)
          ListWord(
            word: w,
            game: _draftFor(w).puzzle!,
            sentence: _draftFor(w).sentence.text.trim(),
          ),
      ],
    );
    await WordLists.save(list);
    if (mounted) Navigator.of(context).pop(list);
  }

  Future<void> _delete() async {
    final list = widget.list!;
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Delete "${list.name}"?'),
        content: const Text('The list goes, but your child\'s results stay.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Keep it'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Palette.red),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (sure != true) return;
    await WordLists.delete(list.id);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return _ParentPage(
      title: widget.list == null ? 'NEW LIST' : 'EDIT LIST',
      actions: [
        if (widget.list != null)
          IconButton(
            iconSize: 26,
            style: _roundButton,
            tooltip: 'Delete list',
            icon: const Icon(Icons.delete_rounded),
            onPressed: _delete,
          ),
      ],
      bottom: Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Why it couldn't be saved (not a pop-up: that would cover
            // the button).
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  _error!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFFB3261E),
                  ),
                ),
              ),
            SizedBox(
              width: double.infinity,
              height: 56,
              child: FilledButton(
                key: const Key('saveList'),
                style: FilledButton.styleFrom(
                  backgroundColor: Palette.pineDark,
                  textStyle: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w900,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(28),
                    side: const BorderSide(color: Palette.ink, width: 3),
                  ),
                ),
                onPressed: _save,
                child: Text(
                  _typed.isEmpty
                      ? 'Save list'
                      : 'Save list (${_typed.length} '
                            '${_typed.length == 1 ? 'word' : 'words'})',
                ),
              ),
            ),
          ],
        ),
      ),
      child: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        children: [
          _Card(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  key: const Key('listName'),
                  controller: _name,
                  textCapitalization: TextCapitalization.sentences,
                  style: _titleStyle,
                  decoration: const InputDecoration(
                    labelText: 'List name',
                    hintText: 'Like "Week 12"',
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    const Icon(Icons.event_rounded, color: Palette.skyDeep),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _testDate == null
                            ? 'Test day (optional)'
                            : 'Test day: ${_dateText(_testDate!)}',
                        style: const TextStyle(
                          fontSize: 16,
                          color: Palette.ink,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (_testDate != null)
                      IconButton(
                        tooltip: 'No test day',
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () => setState(() => _testDate = null),
                      ),
                    TextButton(
                      onPressed: _pickDate,
                      child: Text(_testDate == null ? 'Pick' : 'Change'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          _Card(
            child: TextField(
              key: const Key('listWords'),
              controller: _words,
              minLines: 4,
              maxLines: 10,
              autocorrect: false,
              enableSuggestions: false,
              textCapitalization: TextCapitalization.none,
              style: const TextStyle(fontSize: 18, color: Palette.ink),
              decoration: const InputDecoration(
                labelText: 'Words',
                hintText: 'One word per line, or separated by commas',
                alignLabelWithHint: true,
                border: InputBorder.none,
              ),
            ),
          ),
          if (_typed.isNotEmpty) ...[
            const SizedBox(height: 18),
            const Text(
              'How each word will look in the game',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w900,
                color: Palette.ink,
              ),
            ),
            const Text(
              'Your child picks the missing letters from 3 jumps. Adding a '
              'sentence is optional: without one, the word is read on its '
              'own.',
              style: TextStyle(fontSize: 14, color: Palette.ink),
            ),
            const SizedBox(height: 10),
            for (final w in _typed) ...[
              _wordCard(_draftFor(w)),
              const SizedBox(height: 10),
            ],
          ],
          const SizedBox(height: 12),
        ],
      ),
    );
  }

  Widget _wordCard(_Draft draft) {
    final puzzle = draft.puzzle;
    if (puzzle == null) {
      return _Card(
        child: Row(
          children: [
            const Icon(Icons.error_rounded, color: Palette.red),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                '"${draft.word}": '
                '${RulePuzzleMaker.problemWith(draft.word) ?? 'can\'t be '
                        'made into a jump.'}',
                style: const TextStyle(fontSize: 15, color: Palette.ink),
              ),
            ),
          ],
        ),
      );
    }
    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(text: puzzle.before),
                      const TextSpan(
                        text: ' __ ',
                        style: TextStyle(color: Palette.orange),
                      ),
                      TextSpan(text: puzzle.after),
                    ],
                  ),
                  style: const TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w900,
                    color: Palette.ink,
                  ),
                ),
              ),
              if (draft.puzzles.length > 1)
                TextButton.icon(
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Other letters'),
                  onPressed: () => setState(
                    () => draft.pick = (draft.pick + 1) % draft.puzzles.length,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              for (final option in puzzle.options)
                _OptionChip(option, right: puzzle.isCorrect(option)),
            ],
          ),
          const SizedBox(height: 6),
          TextField(
            controller: draft.sentence,
            textCapitalization: TextCapitalization.sentences,
            style: const TextStyle(fontSize: 15, color: Palette.ink),
            decoration: InputDecoration(
              isDense: true,
              hintText: 'Sentence (optional), like "The ${draft.word} is…"',
            ),
          ),
        ],
      ),
    );
  }

  static String _dateText(DateTime d) {
    const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${days[d.weekday - 1]}, ${months[d.month - 1]} ${d.day}';
  }
}

/// One of a word's 3 choices: the right one in green with a tick.
class _OptionChip extends StatelessWidget {
  const _OptionChip(this.letters, {required this.right});

  final String letters;
  final bool right;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(
        color: right ? const Color(0xFFDDF7E8) : Palette.snow,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: right ? Palette.pineDark : Palette.inkSoft,
          width: 2,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (right) ...[
            const Icon(Icons.check_rounded, size: 18, color: Palette.pineDark),
            const SizedBox(width: 2),
          ],
          Text(
            letters,
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: right ? Palette.pineDark : Palette.ink,
            ),
          ),
        ],
      ),
    );
  }
}
