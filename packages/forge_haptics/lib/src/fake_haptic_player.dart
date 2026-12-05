import 'haptic_pattern.dart';
import 'haptic_player.dart';

/// A [HapticPlayer] for tests that records, in order, each [HapticTap] and
/// [HapticPattern] it would have played; while switched off it records
/// nothing.
class FakeHapticPlayer implements HapticPlayer {
  /// [HapticTap]s and [HapticPattern]s.
  final played = <Object>[];

  /// How many times [stop] was called, by the app or by switching off.
  int stops = 0;

  bool _enabled = true;

  @override
  bool get enabled => _enabled;

  @override
  set enabled(bool value) {
    _enabled = value;
    if (!value) stops++;
  }

  @override
  Future<void> tap(HapticTap tap) async {
    if (_enabled) played.add(tap);
  }

  @override
  Future<void> play(HapticPattern pattern) async {
    if (_enabled) played.add(pattern);
  }

  @override
  Future<void> stop() async => stops++;
}
