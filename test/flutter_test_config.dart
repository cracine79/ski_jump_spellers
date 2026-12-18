import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ski_jump_spellers/data/characters.dart';
import 'package:ski_jump_spellers/game/landing_sheet.dart';
import 'package:ski_jump_spellers/game/obstacle_sheet.dart';
import 'package:ski_jump_spellers/game/skier_sheet.dart';

/// Runs before every test file.
///
/// Loads every skier's and the obstacles' sprite sheets once, for real, before
/// any test starts.
/// Inside a widget test, time is pretend, and decoding an image can wait
/// forever; with the sheet already loaded, the game gets it straight away.
///
/// Also gives shared_preferences (the device storage) an empty pretend
/// store, so screens that save things work in tests.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  for (final c in characters) {
    if (c.hasArt) await SkierSheet.load(c.artFolder);
  }
  await ObstacleSheet.load();
  await LandingSheet.load();
  SharedPreferences.setMockInitialValues({});
  await testMain();
}
