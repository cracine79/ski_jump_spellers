import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ski_jump_spellers/data/privacy_policy.dart';
import 'package:ski_jump_spellers/screens/settings_screen.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('the privacy policy is behind the grown-up question', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: SettingsScreen()));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Privacy Policy'), 100);
    await tester.tap(find.text('Privacy Policy'));
    await tester.pumpAndSettle();
    expect(find.text('Grown-ups only'), findsOneWidget);
    expect(find.textContaining('To read the privacy policy'), findsOneWidget);

    final sum = RegExp(r'(\d) × (\d)').firstMatch(
      tester
          .widgetList<Text>(find.byType(Text))
          .map((t) => t.data ?? '')
          .firstWhere((t) => t.contains('×')),
    )!;
    final answer = int.parse(sum.group(1)!) * int.parse(sum.group(2)!);
    await tester.enterText(
      find.byKey(const Key('parentGateAnswer')),
      '$answer',
    );
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    expect(find.text('PRIVACY'), findsWidgets);
    expect(find.text(privacyPolicy.first.$1), findsOneWidget);
  });

  testWidgets('Settings thanks the music author', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: SettingsScreen()));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.byKey(const Key('musicCredit')), 100);
    expect(find.text(musicCredit), findsOneWidget);
  });
}
