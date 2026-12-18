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
