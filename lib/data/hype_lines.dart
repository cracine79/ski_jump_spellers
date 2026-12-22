/// What the game shows and says when a jump is coming up.
///
/// Edit, add or remove lines freely. Each one has:
///  - [HypeLine.banner]: the big text that slides in on screen
///  - [HypeLine.spoken]: what the voice says. `{word}` is replaced with the
///    spelling word, and must appear exactly once (the sentence that's
///    spoken next says the word again, and we never say it a third time).
///    If a line's wording happens to contain the word (e.g. "jump"), the
///    game skips that line for that word.
class HypeLine {
  const HypeLine(this.banner, this.spoken);

  final String banner;
  final String spoken;

  /// The spoken line with the real word filled in.
  String spokenFor(String word) => spoken.replaceAll('{word}', word);

  /// True if the line's own wording already contains [word] (like "jump"
  /// in "Gnarly jump coming up!"). Using it would say the word an extra time.
  bool alreadySays(String word) => RegExp(
    '\\b${RegExp.escape(word)}\\b',
    caseSensitive: false,
  ).hasMatch(spoken.replaceAll('{word}', ''));
}

const List<HypeLine> hypeLines = [
  HypeLine('GNARLY JUMP AHEAD!', 'Gnarly jump coming up! Spell {word}!'),
  HypeLine('BIG AIR AHEAD!', 'Big air ahead! Spell {word}!'),
  HypeLine('HOLD ON TIGHT!', 'Hold on tight! Spell {word}!'),
  HypeLine('HERE WE GO!', 'Here we go! Spell {word}!'),
  HypeLine('RADICAL RAMP!', 'Radical ramp ahead! Spell {word}!'),
  HypeLine('GET READY TO FLY!', 'Get ready to fly! Spell {word}!'),
];

/// Said before the bonus word, after a perfect run. The banner always says
/// "BONUS WORD!" (see WordFlow.bonusBanner), so only the spoken line is
/// used.
const List<HypeLine> bonusHypeLines = [
  HypeLine(
    'BONUS WORD!',
    'Perfect run! Time for the bonus jump! Spell {word}!',
  ),
  HypeLine(
    'BONUS WORD!',
    'You did it, a perfect run! Now for the big one! Spell {word}!',
  ),
  HypeLine('BONUS WORD!', 'Perfect run! The crowd wants more! Spell {word}!'),
];

/// Shouted when the skier lands the big bonus jump.
const List<String> bonusShouts = [
  'What a jump!',
  'Incredible!',
  'That was amazing!',
];
