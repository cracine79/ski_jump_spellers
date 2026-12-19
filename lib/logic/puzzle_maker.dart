import '../models/spelling_word.dart';

/// Makes the fill-in-the-gap puzzle for a word a grown-up typed in: which
/// letters to hide, and two believable wrong choices.
///
/// The game only talks to this interface, so a smarter maker (an AI one,
/// later) can take the place of [RulePuzzleMaker] without changing the
/// screens.
abstract interface class PuzzleMaker {
  /// Every puzzle that could be made for [word], best first. Empty if
  /// none can be made (see [RulePuzzleMaker.problemWith]).
  List<WordGame> puzzlesFor(String word);
}

/// One spelling pattern: a chunk of letters that's easy to get wrong, and
/// what children often write instead.
class _Pattern {
  const _Pattern(
    this.name,
    this.chunk,
    this.mixUps, {
    this.where = _anywhere,
    this.minLength = 0,
    this.afterConsonant = false,
  });

  final String name;

  /// The letters to hide (lowercase).
  final String chunk;

  /// Two wrong choices, in order of preference (more are fallbacks, used
  /// if one of the first two can't be used).
  final List<String> mixUps;

  /// Where in the word the chunk has to be.
  final _Where where;

  /// Only in words at least this long.
  final int minLength;

  /// Only straight after a consonant (table, but not smile).
  final bool afterConsonant;
}

enum _Where { anywhere, start, end }

const _anywhere = _Where.anywhere;
const _start = _Where.start;
const _end = _Where.end;

/// Makes puzzles from spelling patterns: silent letters (kn, wr), vowel
/// pairs (ea, ou), endings (-tion, -dge), double letters, the "magic e",
/// and, for anything else, a short vowel. Works offline and for free.
///
/// The pattern found earliest in [_patterns] wins, so the trickiest part
/// of a word is the one hidden. Other patterns in the word make the other
/// puzzles a grown-up can switch to ("Try other letters").
class RulePuzzleMaker implements PuzzleMaker {
  const RulePuzzleMaker();

  /// The longest word that can be added.
  static const int maxLength = 20;

  /// Trickiest first.
  static const List<_Pattern> _patterns = [
    // Silent letters and tricky starts.
    _Pattern('silent_letter', 'kn', ['n', 'gn', 'nn'], where: _start),
    _Pattern('silent_letter', 'wr', ['r', 'rw', 'w'], where: _start),
    _Pattern('silent_letter', 'gn', ['n', 'kn', 'g'], where: _start),
    _Pattern('silent_letter', 'wh', ['w', 'h', 'hw'], where: _start),
    _Pattern('silent_letter', 'mb', ['m', 'mm', 'b'], where: _end),
    _Pattern('digraph', 'ph', ['f', 'ff', 'p']),
    // Endings.
    _Pattern('ending', 'tion', ['sion', 'shun', 'cion']),
    _Pattern('ending', 'sion', ['tion', 'shun', 'zion']),
    _Pattern('ending', 'ture', ['cher', 'chure', 'tur']),
    _Pattern('ending', 'dge', ['ge', 'j', 'dj']),
    _Pattern('ending', 'tch', ['ch', 'sh', 'tsh']),
    _Pattern(
      'ending',
      'le',
      ['el', 'al', 'il'],
      where: _end,
      afterConsonant: true,
    ),
    _Pattern('ending', 'ck', ['k', 'c', 'kk'], where: _end),
    _Pattern('ending', 'ed', ['d', 't', 'id'], where: _end, minLength: 5),
    // Vowel teams.
    _Pattern('vowel_team', 'igh', ['ie', 'y', 'i']),
    _Pattern('vowel_team', 'ough', ['off', 'uff', 'ow']),
    _Pattern('vowel_team', 'augh', ['af', 'aw', 'off']),
    _Pattern('vowel_team', 'ai', ['ay', 'a', 'ae']),
    _Pattern('vowel_team', 'ay', ['ai', 'a', 'ey']),
    _Pattern('vowel_team', 'ee', ['ea', 'e', 'ie']),
    _Pattern('vowel_team', 'ea', ['ee', 'e', 'ae']),
    _Pattern('vowel_team', 'oa', ['o', 'ow', 'oe']),
    _Pattern('vowel_team', 'oo', ['u', 'ew', 'ou']),
    _Pattern('vowel_team', 'ou', ['ow', 'oo', 'o']),
    _Pattern('vowel_team', 'ow', ['ou', 'o', 'oa']),
    _Pattern('vowel_team', 'oi', ['oy', 'o', 'oe']),
    _Pattern('vowel_team', 'oy', ['oi', 'o', 'ui']),
    _Pattern('vowel_team', 'au', ['aw', 'o', 'a']),
    _Pattern('vowel_team', 'aw', ['au', 'o', 'a']),
    _Pattern('vowel_team', 'ew', ['oo', 'ue', 'u']),
    _Pattern('vowel_team', 'ue', ['oo', 'ew', 'u']),
    _Pattern('vowel_team', 'ie', ['ei', 'y', 'ee']),
    _Pattern('vowel_team', 'ei', ['ie', 'ee', 'ay']),
    _Pattern(
      'ending',
      'y',
      ['ee', 'ey', 'ie'],
      where: _end,
      minLength: 3,
      afterConsonant: true,
    ),
    // Bossy r.
    _Pattern('r_controlled', 'er', ['ir', 'ur', 'ar']),
    _Pattern('r_controlled', 'ir', ['er', 'ur', 'ar']),
    _Pattern('r_controlled', 'ur', ['er', 'ir', 'or']),
    _Pattern('r_controlled', 'or', ['ar', 'er', 'our']),
    _Pattern('r_controlled', 'ar', ['or', 'er', 'aur']),
    // Double letters.
    _Pattern('double_letter', 'll', ['l', 'le', 'w']),
    _Pattern('double_letter', 'ss', ['s', 'c', 'z']),
    _Pattern('double_letter', 'tt', ['t', 'd', 'dd']),
    _Pattern('double_letter', 'pp', ['p', 'b', 'bb']),
    _Pattern('double_letter', 'ff', ['f', 'ph', 'v']),
    _Pattern('double_letter', 'mm', ['m', 'n', 'nn']),
    _Pattern('double_letter', 'nn', ['n', 'm', 'mm']),
    _Pattern('double_letter', 'rr', ['r', 'w', 'wr']),
    _Pattern('double_letter', 'dd', ['d', 't', 'tt']),
    _Pattern('double_letter', 'bb', ['b', 'p', 'pp']),
    _Pattern('double_letter', 'gg', ['g', 'j', 'gh']),
    _Pattern('double_letter', 'zz', ['z', 's', 'ss']),
    _Pattern('double_letter', 'cc', ['c', 'k', 'ck']),
    // Other consonant teams.
    _Pattern('digraph', 'ch', ['sh', 'tch', 'c']),
    _Pattern('digraph', 'sh', ['ch', 's', 'sch']),
    _Pattern('digraph', 'th', ['f', 'v', 'd']),
    _Pattern('digraph', 'qu', ['kw', 'q', 'cw']),
  ];

  /// What children write instead of a single short vowel.
  static const Map<String, List<String>> _vowelMixUps = {
    'a': ['e', 'u', 'o'],
    'e': ['i', 'a', 'u'],
    'i': ['e', 'a', 'y'],
    'o': ['u', 'a', 'aw'],
    'u': ['o', 'a', 'oo'],
    'y': ['i', 'ie', 'e'],
  };

  /// A "magic e" word's ending spelled other ways (C is the consonant):
  /// "bike" might be written "byke" or "bik".
  static const Map<String, List<String>> _magicEMixUps = {
    'a': ['aiC', 'aC', 'ayC'],
    'e': ['eeC', 'eC', 'eaC'],
    'i': ['yCe', 'iC', 'iCe'],
    'o': ['oaC', 'oC', 'owC'],
    'u': ['ooC', 'uC', 'ewC'],
  };

  /// Letters that look or sound alike, for words with no vowel to hide.
  static const Map<String, List<String>> _consonantMixUps = {
    'b': ['d', 'p', 'bb'],
    'c': ['k', 's', 'ck'],
    'd': ['b', 't', 'dd'],
    'f': ['ph', 'v', 'ff'],
    'g': ['j', 'q', 'gg'],
    'h': ['n', 'k', 'hh'],
    'j': ['g', 'dj', 'i'],
    'k': ['c', 'ck', 'q'],
    'l': ['ll', 'i', 'w'],
    'm': ['n', 'mm', 'w'],
    'n': ['m', 'nn', 'h'],
    'p': ['b', 'q', 'pp'],
    'q': ['k', 'g', 'p'],
    'r': ['w', 'rr', 'l'],
    's': ['c', 'z', 'ss'],
    't': ['d', 'f', 'tt'],
    'v': ['f', 'w', 'u'],
    'w': ['v', 'u', 'r'],
    'x': ['ks', 'z', 'cks'],
    'z': ['s', 'x', 'ss'],
  };

  static const String _vowels = 'aeiou';

  /// Why [word] can't be added (null if it can).
  static String? problemWith(String word) {
    if (word.isEmpty) return 'Type a word.';
    if (!RegExp(r'^[A-Za-z]+$').hasMatch(word)) {
      return 'Use letters only (one word, no spaces).';
    }
    if (word.length < 2) return 'Words need at least 2 letters.';
    if (word.length > maxLength) {
      return 'Words can have up to $maxLength letters.';
    }
    return null;
  }

  @override
  List<WordGame> puzzlesFor(String word) {
    if (problemWith(word) != null) return const [];
    final lower = word.toLowerCase();
    final found = <WordGame>[];
    final usedGaps = <(int, int)>{};

    void add(String pattern, int at, String chunk, List<String> mixUps) {
      if (!usedGaps.add((at, chunk.length))) return;
      // The puzzle must leave some of the word showing.
      if (chunk.length >= word.length) return;
      final answer = word.substring(at, at + chunk.length);
      final wrong = <String>[];
      for (final m in mixUps) {
        final option = _matchCase(m, answer);
        if (option.toLowerCase() == chunk) continue;
        if (wrong.any((w) => w.toLowerCase() == option.toLowerCase())) {
          continue;
        }
        wrong.add(option);
        if (wrong.length == WordGame.optionCount - 1) break;
      }
      if (wrong.length < WordGame.optionCount - 1) return;
      // An answer with "wh" needs "w" as one of the wrong choices.
      if (chunk.contains('wh') && !wrong.contains(_matchCase('w', answer))) {
        wrong[1] = _matchCase('w', answer);
        if (wrong[0] == wrong[1]) return;
      }
      found.add(
        WordGame(
          display:
              '${word.substring(0, at)}_${word.substring(at + chunk.length)}',
          missing: answer,
          options: [answer, ...wrong],
          pattern: pattern,
          difficulty: _difficulty(word, pattern),
        ),
      );
    }

    // 1. Spelling patterns, trickiest first.
    for (final p in _patterns) {
      if (lower.length < p.minLength) continue;
      for (final at in _positions(lower, p.chunk, p.where)) {
        if (p.afterConsonant && (at == 0 || _vowels.contains(lower[at - 1]))) {
          continue;
        }
        add(p.name, at, p.chunk, p.mixUps);
      }
    }

    // 2. The "magic e": a vowel, one consonant, then a final e (bike,
    //    stone). Hide the vowel, the consonant and the e together.
    final magic = RegExp(r'([aeiou])([^aeiou])e$').firstMatch(lower);
    if (magic != null) {
      final vowel = magic.group(1)!, consonant = magic.group(2)!;
      add('magic_e', magic.start, lower.substring(magic.start), [
        for (final m in _magicEMixUps[vowel]!) m.replaceAll('C', consonant),
      ]);
    }

    // 3. Any single vowel (and a y that sounds like one), as a fallback.
    for (var i = 0; i < lower.length; i++) {
      final c = lower[i];
      final isVowel = _vowels.contains(c) || (c == 'y' && i > 0);
      if (!isVowel) continue;
      add('short_vowel', i, c, _vowelMixUps[c]!);
    }

    // 4. No vowel at all ("hmm", "shh"): any single letter.
    if (found.isEmpty) {
      for (var i = 0; i < lower.length; i++) {
        final mixUps = _consonantMixUps[lower[i]];
        if (mixUps != null) add('consonant', i, lower[i], mixUps);
      }
    }

    return found;
  }

  /// Where [chunk] appears in [word], allowed by [where].
  static Iterable<int> _positions(
    String word,
    String chunk,
    _Where where,
  ) sync* {
    switch (where) {
      case _Where.start:
        if (word.startsWith(chunk)) yield 0;
      case _Where.end:
        if (word.endsWith(chunk)) yield word.length - chunk.length;
      case _Where.anywhere:
        var at = word.indexOf(chunk);
        while (at >= 0) {
          yield at;
          at = word.indexOf(chunk, at + 1);
        }
    }
  }

  /// [option] in capitals if the hidden letters start with one (a name
  /// like "Thursday" keeps its capital in every choice).
  static String _matchCase(String option, String answer) {
    final capital = answer[0] != answer[0].toLowerCase();
    if (!capital) return option;
    return option[0].toUpperCase() + option.substring(1);
  }

  static int _difficulty(String word, String pattern) {
    if (pattern == 'short_vowel' && word.length <= 4) return 1;
    if (word.length <= 5) return pattern == 'short_vowel' ? 1 : 2;
    if (word.length <= 7) return 2;
    return 3;
  }
}
