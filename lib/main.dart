import 'package:material_ui/material_ui.dart';

import 'game/theme.dart';
import 'logic/app_settings.dart';
import 'screens/start_screen.dart';

Future<void> main() async {
  // Read the saved settings (sound, words per course) before showing
  // anything.
  WidgetsFlutterBinding.ensureInitialized();
  await AppSettings.load();
  runApp(const SkiJumpSpellersApp());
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
      home: const StartScreen(),
    );
  }
}
