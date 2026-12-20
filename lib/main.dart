import 'package:material_ui/material_ui.dart';

import 'game/theme.dart';

import 'dart:async';

import 'logic/app_settings.dart';
import 'logic/word_lists.dart';
import 'screens/start_screen.dart';
import 'screens/word_picker_screen.dart';
import 'services/music.dart';
import 'logic/themes.dart';

Future<void> main() async {
  // Read the saved settings (sound, music, words per course) before
  // showing anything.
  WidgetsFlutterBinding.ensureInitialized();
  await AppSettings.load();
  await ThemeShop.load(DeviceThemeStore());
  await WordLists.load();
  runApp(const SkiJumpSpellersApp());
  unawaited(Music.start());
}

class SkiJumpSpellersApp extends StatelessWidget {
  const SkiJumpSpellersApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Ski Jump Spellers',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Palette.sky),
      ),
      // The first time, ask the player's grade before anything else.
      home: AppSettings.grade.value == 0
          ? const GradeScreen(next: StartScreen())
          : const StartScreen(),
    );
  }
}
