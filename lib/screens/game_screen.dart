import 'dart:async';
import 'dart:math';

import 'package:flame/game.dart';
import 'package:material_ui/material_ui.dart';

import '../data/characters.dart';
import '../game/debug_tweaks.dart';
import '../game/ski_game.dart';
import '../game/theme.dart';
import '../game/word_manager.dart';
import '../logic/word_lists.dart';
import '../game/landing_sheet.dart';
import '../game/obstacle_sheet.dart';
import '../game/skier_sheet.dart';
import '../logic/app_settings.dart';
import '../logic/badges.dart';
import '../logic/trick_log.dart';
import '../logic/play_log.dart';
import '../logic/themes.dart';
import '../game/components/scenery.dart' show SceneryArt;
import '../logic/word_choice.dart';
import '../logic/high_scores.dart';
import '../logic/reaction.dart';
import '../logic/run_rating.dart';
import '../logic/run_stats.dart';
import '../logic/snowflake_bank.dart';
import '../logic/star_bank.dart';
import '../logic/word_flow.dart';
import '../services/sound_effects.dart';
import '../services/voice_speaker.dart';
import '../services/music.dart';
import 'characters_screen.dart';
import 'widgets/hud.dart';
import 'widgets/jump_overlays.dart';
import 'widgets/results_panel.dart';

/// Hosts the Flame game, with Flutter widgets layered on top: along the
/// top, the back button, coins and score, and course progress; in the
/// bottom corners, the skier's face, streak and lives, and the replay
/// button; plus the jump banner and the results.
///
/// This is a StatefulWidget so the game is created once and kept, even if
/// Flutter rebuilds the screen.
class GameScreen extends StatefulWidget {
  /// [wordFlow] can be passed in by tests (with a fake voice). Normally
  /// it's left out and the screen makes a real one.
  ///
  /// [courseLength] is the number of words in the course. Left out, it
  /// comes from the debug panel (which starts at the default in
  /// GameSettings).
  ///
  /// [snowflakeBank] and [starBank] keep the lifetime totals,
  /// [badgeStore] the badges and [highScoreStore] the high scores. Left
  /// out, they're saved on the device.
  const GameScreen({
    super.key,
    this.wordFlow,
    this.courseLength,
    this.snowflakeBank,
    this.starBank,
    this.badgeStore,
    this.highScoreStore,
    this.trickLog,
    this.playLog,
    this.themeStore,
  });

  final WordFlow? wordFlow;
  final int? courseLength;
  final SnowflakeBank? snowflakeBank;
  final StarBank? starBank;
  final BadgeStore? badgeStore;
  final HighScoreStore? highScoreStore;
  final TrickLog? trickLog;
  final PlayLog? playLog;
  final ThemeStore? themeStore;

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> {
  late final WordFlow _flow =
      widget.wordFlow ??
      WordFlow(
        speaker: VoiceSpeaker(),
        sounds: GameSounds(),
        // The list picked in Settings (or the built-in words). Saves how
        // the player does with each word on the device.
        manager: WordManager(
          WordLists.activeWords,
          store: DeviceWordStatsStore(),
        ),
      );
  // A list shorter than the course makes a shorter course, so no word
  // comes up twice (except a missed word's second try). But a course is
  // always at least [AppSettings.minWords] long: a tiny list repeats.
  late final RunStats _stats = RunStats(
    courseLength: min(
      widget.courseLength ?? DebugTweaks.wordsPerCourse.value,
      max(_flow.manager.wordCount, AppSettings.minWords),
    ),
  );
  final Reaction _reaction = Reaction();
  late final SkiGame _game = SkiGame(
    wordFlow: _flow,
    stats: _stats,
    reaction: _reaction,
  );

  late final SnowflakeBank _bank =
      widget.snowflakeBank ?? DeviceSnowflakeBank();

  late final StarBank _starBank = widget.starBank ?? DeviceStarBank();

  late final BadgeStore _badgeStore = widget.badgeStore ?? DeviceBadgeStore();

  late final TrickLog _trickLog = widget.trickLog ?? DeviceTrickLog();

  late final PlayLog _playLog = widget.playLog ?? DevicePlayLog();

  late final ThemeStore _themeStore = widget.themeStore ?? DeviceThemeStore();

  late final HighScoreStore _highScores =
      widget.highScoreStore ?? DeviceHighScoreStore();

  /// The lifetime totals, once this run has been added to them.
  final ValueNotifier<SavedTotals?> _saved = ValueNotifier(null);
  bool _banked = false;

  /// When the run ends, add its snowflakes and stars to the lifetime
  /// totals (once), see if the stars unlocked a new character, hand out
  /// any badges earned, and put the score on the high score board.
  Future<void> _bankTotals() async {
    if (!_stats.ended || _banked) return;
    _banked = true;
    final stars = RunRating.starsFor(_stats);
    final starsBefore = await _starBank.total();
    final starsNow = await _starBank.add(stars);
    final snowflakes = await _bank.add(_stats.snowflakesEarned);
    final unlocked = unlockedBetween(starsBefore, starsNow);
    final tricks = await TrickBook.add(
      _trickLog,
      AppSettings.character.id,
      _stats.tricksLanded,
    );
    final history = await _playLog.load();
    history.addRun(
      categoryId: WordChoice.categoryOf(WordLists.activeId.value)?.id,
      homework: WordLists.active != null,
      characterId: AppSettings.character.id,
      finished: _stats.finishedCourse,
      now: DateTime.now(),
    );
    await _playLog.save(history);
    final owned = await _themeStore.owned();
    final allThemesOwned = allThemes
        .where((t) => t.price > 0)
        .every((t) => owned.contains(t.id));
    final badges = await BadgeBook.award(
      _badgeStore,
      (runs) => _badgeFacts(
        runs,
        stars: starsNow,
        snowflakes: snowflakes,
        tricks: tricks,
        history: history,
        allThemesOwned: allThemesOwned,
      ),
    );
    final run = HighScore(
      score: _stats.totalScore,
      words: _stats.courseLength,
      characterId: AppSettings.character.id,
      date: DateTime.now(),
      stars: stars,
    );
    final place = await HighScores.add(_highScores, run);
    if (place != null) _highScoreRun = run;
    final lastInitials = await _highScores.lastInitials();
    if (!mounted) return;
    _saved.value = SavedTotals(
      stars: starsNow,
      snowflakes: snowflakes,
      unlocked: unlocked,
      badges: badges,
      highScorePlace: place,
      lastInitials: lastInitials,
    );
    // (An unlock plays its fanfare when the big reveal appears.)
  }

  /// This run, if it made the high score board (for its initials).
  HighScore? _highScoreRun;

  /// The player typed their initials for this run's high score.
  Future<void> _saveInitials(String initials) async {
    final run = _highScoreRun;
    if (run == null) return;
    await HighScores.setInitials(_highScores, run, initials);
  }

  /// What this run and the lifetime totals add up to, for the badges.
  BadgeFacts _badgeFacts(
    int runsPlayed, {
    required int stars,
    required int snowflakes,
    required Map<String, Set<String>> tricks,
    required PlayHistory history,
    required bool allThemesOwned,
  }) {
    final manager = _flow.manager;
    final wordStats = manager.allStats;
    final list = WordLists.active;
    final progress = list == null ? null : ListProgress(list, wordStats);
    final days = progress?.daysToTest;
    return BadgeFacts(
      finished: _stats.finishedCourse,
      courseLength: _stats.courseLength,
      wordsRight: _stats.wordsRight,
      obstaclesHit: _stats.obstaclesHit,
      snowflakesOffered: _stats.snowflakesOffered,
      snowflakesMissed: _stats.snowflakesMissed,
      longestJump: _stats.longestJump,
      topSpeed: _stats.topSpeed,
      bestStreak: _stats.bestStreak,
      comebacks: manager.comebacks,
      wordsMastered: wordStats.values.where((s) => s.everMastered).length,
      listReadyForTest:
          progress != null &&
          progress.total > 0 &&
          progress.toGo == 0 &&
          (days == null || days >= 0),
      runsPlayed: runsPlayed,
      charactersUnlocked: characters.every((c) => c.starsNeeded <= stars),
      snowflakesTotal: snowflakes,
      masteredWords: {
        for (final s in wordStats.values)
          if (s.everMastered) s.word,
      },
      signatureCharacters: TrickBook.withOwnTrick(tricks),
      superstarCharacters: TrickBook.withOwnTrick(tricks, superTricks: true),
      trickCollectorCharacters: TrickBook.withEveryTrick(tricks),
      superTricks: _stats.superTricks,
      longestWordRight: manager.answers
          .where((a) => a.correct)
          .fold(0, (most, a) => a.word.length > most ? a.word.length : most),
      masteredAfterMisses: wordStats.values.any(
        (s) => s.everMastered && s.timesWrong >= 3,
      ),
      categoriesPlayed: history.categories.length,
      homeworkRuns: history.homeworkRuns,
      bestDayStreak: history.bestDayStreak,
      charactersFinishedWith: history.finishedWith.length,
      allThemesOwned: allThemesOwned,
      characterId: AppSettings.character.id,
      wipeouts: _stats.startingLives - _stats.lives,
    );
  }

  @override
  void initState() {
    super.initState();
    _stats.addListener(_bankTotals);
    unawaited(_flow.sounds.preload());
    unawaited(Music.setInGame(true)); // Quieter, for the voice.
    unawaited(SkierSheet.load()); // The skier's pictures.
    unawaited(ObstacleSheet.load()); // The obstacles' pictures.
    unawaited(LandingSheet.load()); // The landings' pictures.
    final theme = ActiveTheme.current.value;
    if (theme.ownScenery) {
      unawaited(SceneryArt.forTheme(theme.id)); // The roadside pictures.
    }
    unawaited(_flow.manager.load());
  }

  @override
  void dispose() {
    unawaited(Music.setInGame(false));
    // Stop talking when leaving the game. Only dispose a flow we made.
    _flow.stop();
    if (widget.wordFlow == null) _flow.dispose();
    _stats.removeListener(_bankTotals);
    _stats.dispose();
    // The start screen's list progress may have changed.
    unawaited(_flow.manager.saved.then((_) => WordLists.resultsChanged()));
    _reaction.dispose();
    _saved.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          GameWidget(game: _game),
          SafeArea(
            child: Stack(
              children: [
                // Top: back button and the coins-and-score pill, with the
                // course progress bar under them. The game is told where
                // this ends, so the floating letters wait below it.
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      LayoutReporter(
                        onRect: (rect) => _game.hudBottom = rect.bottom,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Row(
                                children: [
                                  _backButton(context),
                                  const SizedBox(width: 8),
                                  // A little smaller on narrow phones.
                                  Speedometer(
                                    mph: _game.speedMph,
                                    size: MediaQuery.sizeOf(context).width < 360
                                        ? 42
                                        : 50,
                                  ),
                                  const SizedBox(width: 8),
                                  // Shrinks to fit if the numbers get long.
                                  Expanded(
                                    child: Align(
                                      alignment: Alignment.centerRight,
                                      child: FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: ScorePill(
                                          stats: _stats,
                                          onSnowflakeSpot: (rect) =>
                                              _game.snowflakeTarget =
                                                  rect.center,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              CourseProgressBar(
                                stats: _stats,
                                maxWidth: 520,
                                headSize: 32,
                              ),
                            ],
                          ),
                        ),
                      ),
                      // The bonus word, once right, just under the counters
                      // (outside the reported area, so nothing else moves).
                      BonusWordBanner(flow: _flow),
                    ],
                  ),
                ),
                // Bottom left: the skier's reacting face, with the streak
                // flame and the lives beside it.
                Positioned(
                  left: 16,
                  bottom: 12,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      ReactionPortrait(reaction: _reaction, size: 60),
                      const SizedBox(width: 8),
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          StreakMeter(stats: _stats),
                          const SizedBox(height: 6),
                          LivesRow(stats: _stats, size: 28),
                        ],
                      ),
                    ],
                  ),
                ),
                Align(
                  alignment: const Alignment(0, -0.55),
                  child: JumpBanner(flow: _flow),
                ),
                Positioned(
                  right: 16,
                  bottom: 16,
                  child: ReplayButton(flow: _flow),
                ),
                // The bonus jump: pick a trick. Below the skier, who hangs
                // high in the air, on the empty snow.
                Align(
                  alignment: const Alignment(0, 0.42),
                  child: TrickPicker(
                    choices: _game.trickChoices,
                    onPick: _game.pickTrick,
                  ),
                ),
              ],
            ),
          ),
          ResultsPanel(
            stats: _stats,
            saved: _saved,
            missedWords: () => _flow.manager.missedThisRun,
            listProgress: () {
              final list = WordLists.active;
              return list == null
                  ? null
                  : ListProgress(list, _flow.manager.allStats);
            },
            newlyMastered: () => _flow.manager.newlyMastered,
            onInitials: _saveInitials,
            onSpeak: (word) async {
              await _flow.speaker.stop();
              await _flow.speaker.speak(word, emphasize: word);
            },
            onPlayAgain: _playAgain,
            onCharacters: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => CharactersScreen(starBank: widget.starBank),
              ),
            ),
            onHome: () => Navigator.of(context).pop(),
          ),
        ],
      ),
    );
  }

  /// A fresh run: swap this screen for a new one.
  void _playAgain() {
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => GameScreen(
          wordFlow: widget.wordFlow,
          courseLength: widget.courseLength,
          snowflakeBank: widget.snowflakeBank,
          starBank: widget.starBank,
          badgeStore: widget.badgeStore,
          highScoreStore: widget.highScoreStore,
        ),
      ),
    );
  }

  Widget _backButton(BuildContext context) {
    return IconButton(
      iconSize: 28,
      style: IconButton.styleFrom(
        backgroundColor: Palette.snowHighlight,
        foregroundColor: Palette.ink,
        side: const BorderSide(color: Palette.ink, width: 3),
      ),
      icon: const Icon(Icons.arrow_back_rounded),
      tooltip: 'Back',
      onPressed: () => Navigator.of(context).pop(),
    );
  }
}
