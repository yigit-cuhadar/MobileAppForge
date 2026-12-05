import 'dart:async';

import 'package:haptic_kit/haptic_kit.dart' as kit;

import 'haptic_pattern.dart';
import 'haptic_player.dart';

/// The [HapticPlayer] over haptic_kit.
///
/// iOS plays a pattern through Core Haptics; an iPhone without it plays one
/// impact as strong as the pattern's strongest event. Android plays it as
/// a waveform of amplitudes, without sharpness, a tap as 20 ms. A device
/// without a vibrator, and a platform haptic_kit does not support, play
/// nothing.
class KitHapticPlayer implements HapticPlayer {
  bool _enabled = true;

  @override
  bool get enabled => _enabled;

  @override
  set enabled(bool value) {
    _enabled = value;
    if (!value) unawaited(stop());
  }

  @override
  Future<void> tap(HapticTap tap) => _whenAble(
    () => switch (tap) {
      HapticTap.light => kit.Haptics.impact(kit.HapticImpactStyle.light),
      HapticTap.selection => kit.Haptics.selection(),
    },
  );

  @override
  Future<void> play(HapticPattern pattern) => _whenAble(() {
    final builder = kit.HapticPattern.builder();
    for (final e in pattern.events) {
      builder.addEvent(
        kit.HapticEvent(
          intensity: e.intensity,
          sharpness: e.sharpness,
          duration: e.duration,
          relativeTime: e.at,
        ),
      );
    }
    return builder.play();
  });

  @override
  Future<void> stop() => _quietly(kit.Vibration.cancel);

  Future<void> _whenAble(Future<void> Function() call) => _quietly(() async {
    if (!_enabled) return;
    if (!(await kit.HapticSettings.capabilities).hasVibrator) return;
    if (!_enabled) return;
    await call();
  });

  // A haptic is never worth an error: one that cannot play is skipped.
  static Future<void> _quietly(Future<void> Function() call) async {
    try {
      await call();
    } on kit.VibrationException {
      return;
    }
  }
}
