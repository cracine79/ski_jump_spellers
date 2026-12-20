import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ski_jump_spellers/data/sample_words.dart';
import 'package:ski_jump_spellers/data/word_categories.dart';
import 'package:ski_jump_spellers/game/word_manager.dart';
import 'package:ski_jump_spellers/logic/app_settings.dart';
import 'package:ski_jump_spellers/logic/word_choice.dart';
import 'package:ski_jump_spellers/logic/word_lists.dart';
import 'package:ski_jump_spellers/screens/grade_screen.dart';
import 'package:ski_jump_spellers/screens/start_screen.dart';
import 'package:ski_jump_spellers/screens/word_picker_screen.dart';

WordCategory _category(String id) =>
    wordCategories.firstWhere((c) => c.id == id);

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await AppSettings.load();
    await WordLists.load();
  });

  group('choosing built-in words', () {
    test('a category plays only its words', () {
      final shapes = _category('shape_shifters');
      final words = WordChoice.words(WordChoice.category(shapes));
      expect(words, isNotEmpty);
      expect(words.every((w) => w.game.pattern == 'soft_c_g'), isTrue);
      expect(WordChoice.name(WordChoice.category(shapes)), 'Shape-Shifters');
    });

    test('a grade mixes all its categories', () {
      final words = WordChoice.words(WordChoice.grade(2));
      expect(words.length, greaterThan(100));
      expect(
        words.every((w) => categoryFor(w.game.pattern)!.grade == 2),
        isTrue,
      );
      expect(WordChoice.name(WordChoice.grade(2)), 'Mix it up: 2nd grade');
    });

    test('every grade has its own words', () {
      for (final g in [1, 2, 3, 4]) {
        final words = WordChoice.words(WordChoice.grade(g));
        expect(words.length, greaterThan(60), reason: 'grade $g');
        expect(
          words.every((w) => categoryFor(w.game.pattern)!.grade == g),
          isTrue,
        );
      }
    });

    test('too few words falls back to every word', () {
      expect(WordChoice.words('category:no_such_category'), sampleWords);
    });

    test(
      'a grade or category choice is remembered when the app reopens',
      () async {
        for (final id in [WordChoice.grade(3), 'category:shape_shifters']) {
          await WordLists.setActive(id);
          WordLists.activeId.value = '';
          await WordLists.load(); // As if the app was opened again.
          expect(WordLists.activeId.value, id);
        }
      },
    );

    test('the game plays the chosen words', () async {
      final shapes = _category('shape_shifters');
      await WordLists.setActive(WordChoice.category(shapes));
      expect(WordLists.activeWords, WordChoice.wordsIn(shapes));
      expect(WordLists.active, isNull); // Not a typed-in list.
      expect(WordLists.activeName, 'Shape-Shifters');
    });
  });

  testWidgets('the Words button opens the picker on the grade played', (
    tester,
  ) async {
    await WordLists.setActive(WordChoice.grade(3));
    await tester.pumpWidget(
      const MaterialApp(home: StartScreen(animate: false)),
    );
    await tester.pump();
    await tester.tap(find.bySemanticsLabel('Words'));
    await tester.pumpAndSettle();
    expect(find.text('Ninja Letters'), findsOneWidget); // 3rd grade's tab.
  });

  testWidgets('first launch asks the grade, then plays that grade', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: GradeScreen(next: Text('start'), animate: false)),
    );
    expect(find.text('What grade are you in?'), findsWidgets);
    expect(find.text('Bunny Hill'), findsWidgets);
    await tester.tap(find.bySemanticsLabel('2nd grade, Blue Run'));
    await tester.pumpAndSettle();
    expect(AppSettings.grade.value, 2);
    expect(WordLists.activeId.value, 'grade:2');
    expect(find.text('start'), findsOneWidget);
  });

  testWidgets('the picker shows categories with progress, and picks one', (
    tester,
  ) async {
    await AppSettings.setGrade(2);
    await WordLists.setActive(WordChoice.grade(2));
    final store = MemoryWordStatsStore()
      ..saved = {
        for (final w in ['city', 'ice'])
          w: WordStats(word: w, timesSeen: 2, streak: 2),
      };
    await tester.pumpWidget(
      MaterialApp(home: WordPickerScreen(statsStore: store)),
    );
    await tester.pumpAndSettle();

    expect(
      find.bySemanticsLabel(RegExp('^Mix it up, playing')),
      findsOneWidget,
    );
    final shapes = _category('shape_shifters');
    final count = WordChoice.wordsIn(shapes).length;
    await tester.scrollUntilVisible(find.text('Shape-Shifters'), 200);
    expect(find.text('2 of $count mastered'), findsOneWidget);

    await tester.tap(find.text('Shape-Shifters'));
    await tester.pumpAndSettle();
    expect(WordLists.activeId.value, 'category:shape_shifters');
  });

  testWidgets('4th-grade categories can be played', (tester) async {
    await tester.pumpWidget(
      MaterialApp(home: WordPickerScreen(statsStore: MemoryWordStatsStore())),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('4th grade'));
    await tester.pumpAndSettle();
    expect(find.text('Coming soon'), findsNothing);
    await tester.tap(find.text('Word Builders'));
    await tester.pumpAndSettle();
    expect(WordLists.activeId.value, 'category:word_builders');
  });
}
