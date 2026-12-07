import 'haptic_pattern.dart';

/// The system's ready-made taps; on Android they follow the system's
/// touch-feedback setting.
enum HapticTap { light, selection }

/// Plays haptics, or nothing while switched off or on a device without
/// them. Nothing it does throws: a haptic that cannot play is skipped.
/// [KitHapticPlayer] is the real one; [FakeHapticPlayer] records.
abstract interface class HapticPlayer {
  /// The app's own switch, on until set. Turning it off stops a running
  /// pattern.
  bool get enabled;
  set enabled(bool value);

  Future<void> tap(HapticTap tap);

  /// Plays [pattern], replacing one still running.
  Future<void> play(HapticPattern pattern);

  /// Stops a running pattern.
  Future<void> stop();
}
