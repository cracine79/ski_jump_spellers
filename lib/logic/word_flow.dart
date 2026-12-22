import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../data/hype_lines.dart';
import '../game/debug_tweaks.dart';
import '../game/game_settings.dart';
import '../game/word_manager.dart';
import '../models/spelling_word.dart';
import '../services/sound_effects.dart';
import '../services/speech.dart';

/// The phases of one word, always run strictly in this order:
///
///   idle → ANNOUNCE (announcing, speaking) → SHOW GAP (showingWord)
///        → JUMP (answered) → RESULT (result) → CLEAR (clearing) → idle
///
/// A new word can only start from [idle], so nothing from one word can
/// leak into the next.
enum JumpPhase {
  /// Between words: nothing on the sign. The next word may start.
  idle,

  /// ANNOUNCE, part 1: whoosh plays and the banner slides in. The word
  /// sign stays hidden.
  announcing,

  /// ANNOUNCE, part 2: the voice says the hype line, then the sentence.
  /// The word sign stays hidden.
  speaking,

  /// SHOW GAP: the word with its blank is on the sign, and the replay
  /// button is available. Only reached after the sentence has finished.
  showingWord,

  /// JUMP: the player has jumped and their letters are flying into the
  /// gap. Replay is off.
  answered,

  /// RESULT: the letters have landed. The finished word (right) or the
  /// corrected word (wrong) is held on the sign for a moment.
  result,

  /// CLEAR: the sign fades out, all word state is reset, then a short
  /// pause before the next word.
  clearing,
}

/// What's in the gap, once the player has jumped.
enum Answer {
  /// No jump yet.
  none,

  /// The chosen letters are flying toward the gap.
  flying,

  /// The letters landed and they're right.
  correct,

  /// The letters landed and they're wrong (or no jump was taken).
  wrong,

  /// After a wrong answer: the right letters are shown and the word is said.
  corrected,
}

/// Runs the word part of each jump: whoosh and banner, hype line, sentence,
/// then showing the gapped word.
///
/// This class has no graphics in it. The game and the screen *listen* to
/// it (it's a [ChangeNotifier]) and draw whatever its state says:
/// [banner] for the banner, [phase] and [word] for the sign and replay
/// button. That keeps the rules in one testable place.
class WordFlow extends ChangeNotifier {
  WordFlow({
    required this.speaker,
    required this.sounds,
    List<SpellingWord>? words,
    WordManager? manager,
    this.lines = hypeLines,
    this.bonusLines = bonusHypeLines,
    this.shouts = bonusShouts,
    Random? random,
    this.bannerLead = const Duration(milliseconds: 700),
    this.pauseBeforeSentence = const Duration(milliseconds: 250),
    this.fixedCorrectHold,
    this.fixedWrongHold,
    this.fadeOut = const Duration(
      milliseconds: (GameSettings.wordFadeOut * 1000) ~/ 1,
    ),
    this.pauseBeforeNext = const Duration(
      milliseconds: (GameSettings.pauseBetweenWords * 1000) ~/ 1,
    ),
  }) : assert(words != null || manager != null, 'Give words or a manager'),
       _random = random ?? Random(),
       manager = manager ?? WordManager(words!, random: random);

  final Speaker speaker;
  final SoundEffects sounds;
  final List<HypeLine> lines;

  /// Said before the bonus word, and shouted when its jump is landed.
  final List<HypeLine> bonusLines;
  final List<String> shouts;
  final Random _random;

  /// Chooses the words and records every answer.
  final WordManager manager;

  /// How long the banner and whoosh play before the voice starts.
  final Duration bannerLead;

  /// A short breath between the hype line and the sentence.
  final Duration pauseBeforeSentence;

  /// How long the sign takes to fade out (CLEAR), and the pause after it
  /// before the next word may start.
  final Duration fadeOut, pauseBeforeNext;

  /// Fixed hold times, instead of the debug panel's (tests use these).
  final Duration? fixedCorrectHold, fixedWrongHold;

  /// How long the finished word stays after a right answer: from the
  /// debug panel, unless [fixedCorrectHold] is given.
  Duration get correctHold =>
      fixedCorrectHold ??
      Duration(milliseconds: DebugTweaks.wordHoldCorrectTenths.value * 100);

  /// How long the corrected word stays after a wrong answer.
  Duration get wrongHold =>
      fixedWrongHold ??
      Duration(milliseconds: DebugTweaks.wordHoldWrongTenths.value * 100);

  JumpPhase _phase = JumpPhase.idle;
  JumpPhase get phase => _phase;

  SpellingWord? _word;

  /// The word for the current jump, or null before the first one.
  SpellingWord? get word => _word;

  String? _banner;

  /// The banner text while the banner should be showing, otherwise null.
  String? get banner => _banner;

  Answer _answer = Answer.none;

  /// What's happening in the gap (see [Answer]).
  Answer get answer => _answer;

  String? _guess;

  /// The letters in the gap: the player's choice, then the right letters
  /// after a correction. Null while the gap is empty.
  String? get guess => _guess;

  // Every new sequence bumps this number. A sequence that finds the number
  // has changed knows it's been replaced (or stopped) and quietly ends.
  int _run = 0;

  int _jumpCount = 0;

  /// How many jumps have been started. Goes up by one with each new word.
  int get jumpCount => _jumpCount;

  /// Starts the next word: ANNOUNCE, then SHOW GAP once the sentence has
  /// been said. Only from [JumpPhase.idle]: if the last word hasn't
  /// finished clearing yet, this does nothing.
  Future<void> startJump() => _start();

  /// Text on the banner for the bonus word.
  static const bonusBanner = 'BONUS WORD!';

  bool _bonus = false;

  /// Whether the word now is the bonus word after a perfect run.
  bool get isBonus => _bonus;

  /// After a perfect run: one more word, [word], with its own banner. Its
  /// answer isn't added to the word's history (it's just for fun). Only
  /// from [JumpPhase.idle], like [startJump].
  Future<void> startBonus(SpellingWord word) => _start(bonus: word);

  Future<void> _start({SpellingWord? bonus}) async {
    if (_phase != JumpPhase.idle) return;
    final run = ++_run;
    _jumpCount++;

    // Load the new word only now, after the last one has fully cleared.
    // Start from a clean slate: an empty gap, nothing guessed.
    final word = bonus ?? manager.next();
    final line = pickLine(word.word, bonus: bonus != null);
    _bonus = bonus != null;
    _word = word;
    _banner = bonus != null ? bonusBanner : line.banner;
    _answer = Answer.none;
    _guess = null;
    _set(JumpPhase.announcing);
    unawaited(sounds.whoosh());

    await speaker.stop(); // Cut off anything still being said.
    if (run != _run) return;

    await Future<void>.delayed(bannerLead);
    if (run != _run) return;
    _set(JumpPhase.speaking);

    // How long the sentence will take, looked up while the hype line is
    // said (so the jumps can wait for it: see [voiceAfterShown]).
    final sentence = sentenceFor(word);
    final sentenceLength = speaker
        .lengthOf(sentence, emphasize: word.word)
        .timeout(const Duration(seconds: 1), onTimeout: () => null)
        .catchError((Object _) => null);

    // 1st time the word is said.
    await speaker.speak(line.spokenFor(word.word), emphasize: word.word);
    if (run != _run) return;
    _banner = null;

    // SHOW GAP: the word appears once it has been said, always with an
    // empty blank, while the sentence is said.
    final length = await sentenceLength ?? guessLength(sentence);
    if (run != _run) return;
    _voiceAfterShown = pauseBeforeSentence + length;
    _answer = Answer.none;
    _guess = null;
    if (!_bonus) manager.wordShown(); // Start timing the answer.
    _set(JumpPhase.showingWord);

    // 2nd time: inside the sentence (or on its own, for a word from a
    // typed-in list with no sentence). Never a 3rd.
    await Future<void>.delayed(pauseBeforeSentence);
    if (run != _run) return;
    await speaker.speak(sentence, emphasize: word.word);
  }

  Duration _voiceAfterShown = Duration.zero;

  /// How long the voice goes on after the word appears (the sentence),
  /// so the jumps can come late enough to leave quiet time to think.
  Duration get voiceAfterShown => _voiceAfterShown;

  /// About how long [text] takes to say, when the voice can't tell us
  /// (the phone's own voice): measured on the recorded sentences, a
  /// little generous.
  static Duration guessLength(String text) {
    final words = text.trim().split(RegExp(r'\s+')).length;
    return Duration(milliseconds: 1500 + words * 500);
  }

  /// A random hype line that doesn't already contain [word], so the word
  /// is only said once in it.
  HypeLine pickLine(String word, {bool bonus = false}) {
    final lines = bonus && bonusLines.isNotEmpty ? bonusLines : this.lines;
    final usable = lines.where((l) => !l.alreadySays(word)).toList();
    final pool = usable.isEmpty ? lines : usable;
    return pool[_random.nextInt(pool.length)];
  }

  /// Says the word, then the sentence, again. Only while the word is
  /// showing.
  Future<void> replay() async {
    final word = _word;
    if (word == null || _phase != JumpPhase.showingWord) return;
    final run = ++_run;
    await speaker.stop();
    if (run != _run) return;
    await speaker.speak(word.word, emphasize: word.word);
    if (run != _run) return;
    if (word.sentence.trim().isEmpty) return; // (The word was just said.)
    await Future<void>.delayed(pauseBeforeSentence);
    if (run != _run) return;
    await speaker.speak(word.sentence, emphasize: word.word);
  }

  /// What's said after the hype line: the word's sentence, or the word on
  /// its own if it has no sentence.
  static String sentenceFor(SpellingWord word) =>
      word.sentence.trim().isEmpty ? word.word : word.sentence;

  /// The player jumped on the jump with [letters] (null = a lane with no
  /// jump). The letters start flying toward the gap.
  void chooseLetters(String? letters) {
    if (_phase != JumpPhase.showingWord) return;
    stop(); // Cut off a replay, if one is playing.
    if (!_bonus) manager.recordAnswer(_word!, letters);
    _guess = letters;
    _answer = Answer.flying;
    _set(JumpPhase.answered);
  }

  /// The flying letters have reached the gap: right or wrong? (RESULT)
  void landLetters() {
    final word = _word;
    if (_answer != Answer.flying || word == null) return;
    final guess = _guess;
    _answer = guess != null && word.game.isCorrect(guess)
        ? Answer.correct
        : Answer.wrong;
    _set(JumpPhase.result);
  }

  /// After a right answer, once the skier has landed: keep the finished
  /// word up for [correctHold], then CLEAR.
  Future<void> holdCorrect() async {
    if (_answer != Answer.correct || _phase != JumpPhase.result) return;
    final run = ++_run;
    await speaker.stop();
    await Future<void>.delayed(correctHold);
    if (run != _run) return;
    await _clear(run);
  }

  /// After a wrong answer: puts the right letters in the gap (in green)
  /// and says the word once, so the player sees and hears the right
  /// spelling. Keeps it up for [wrongHold] (or until the word has been
  /// said, if that takes longer), then CLEAR.
  Future<void> showCorrection() async {
    final word = _word;
    if (_answer != Answer.wrong || word == null) return;
    _guess = word.game.missing;
    _answer = Answer.corrected;
    notifyListeners();

    final run = ++_run;
    await speaker.stop();
    if (run != _run) return;
    final hold = wrongHold;
    await Future.wait([
      Future<void>.delayed(hold),
      // In case the voice never says it's finished, don't wait forever.
      speaker
          .speak(word.word, emphasize: word.word)
          .timeout(hold + const Duration(seconds: 3), onTimeout: () {}),
    ]);
    if (run != _run) return;
    await _clear(run);
  }

  /// CLEAR: fade the sign out, reset every bit of word state, pause, then
  /// go back to [JumpPhase.idle] so the next word can start.
  Future<void> _clear(int run) async {
    _set(JumpPhase.clearing);
    unawaited(speaker.stop());
    await Future<void>.delayed(fadeOut);
    if (run != _run) return;
    _resetWord();
    notifyListeners();
    await Future<void>.delayed(pauseBeforeNext);
    if (run != _run) return;
    _set(JumpPhase.idle);
  }

  /// Safety net if something gets stuck (the game calls this if a word
  /// hasn't cleared long after landing): clear straight away.
  void forceClear() {
    stop();
    _resetWord();
    _set(JumpPhase.idle);
  }

  void _resetWord() {
    _word = null;
    _guess = null;
    _answer = Answer.none;
    _banner = null;
  }

  /// The course is over: no more words. Clears the word off the sign and
  /// turns off the replay button.
  void endCourse() {
    stop();
    _resetWord();
    _set(JumpPhase.idle);
  }

  /// Stops all speech and cancels whatever is in progress.
  void stop() {
    _run++;
    unawaited(speaker.stop());
  }

  /// Shouts a random cheer ("What a jump!") when the bonus jump is landed.
  /// Called just after [holdCorrect], which it must not cancel: so it
  /// leaves [_run] alone, and waits a moment for the hold's own
  /// speaker.stop() to go through first.
  Future<void> shout() async {
    if (shouts.isEmpty) return;
    final line = shouts[_random.nextInt(shouts.length)];
    await Future<void>.delayed(const Duration(milliseconds: 150));
    await speaker.speak(line);
  }

  void _set(JumpPhase phase) {
    _phase = phase;
    notifyListeners();
  }

  @override
  void dispose() {
    stop();
    super.dispose();
  }
}
