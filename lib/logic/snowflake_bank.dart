import 'package:shared_preferences/shared_preferences.dart';

/// The lifetime total of snowflakes, kept between runs.
///
/// An interface (like WordStatsStore), so tests can keep the total in
/// memory instead of on the device.
abstract interface class SnowflakeBank {
  /// The total so far (0 the first time).
  Future<int> total();

  /// Adds [count] to the total and saves it. Returns the new total.
  Future<int> add(int count);
}

/// Saves the total on the device with shared_preferences.
class DeviceSnowflakeBank implements SnowflakeBank {
  /// Bump the "v1" if the saved format ever changes.
  static const String key = 'snowflakes_lifetime_v1';

  @override
  Future<int> total() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(key) ?? 0;
  }

  @override
  Future<int> add(int count) async {
    final prefs = await SharedPreferences.getInstance();
    final newTotal = (prefs.getInt(key) ?? 0) + count;
    await prefs.setInt(key, newTotal);
    return newTotal;
  }
}

/// Keeps the total in memory only (forgotten when the app closes).
/// Handy for tests.
class MemorySnowflakeBank implements SnowflakeBank {
  MemorySnowflakeBank([this._total = 0]);

  int _total;

  @override
  Future<int> total() async => _total;

  @override
  Future<int> add(int count) async => _total += count;
}
