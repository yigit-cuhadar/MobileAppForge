import 'dart:async';

import 'package:haptic_kit/haptic_kit.dart' as kit;

import 'haptic_pattern.dart';
import 'haptic_player.dart';

/// The [HapticPlayer] over haptic_kit.
///
/// A [HapticTap] plays the platform's own feedback for a UI event, which
/// follows the system's touch-feedback setting on Android: [HapticTap.light]
/// as a gesture starting (iOS: a light impact), [HapticTap.selection] as a
/// segment tick (iOS: selection changed).
///
/// iOS plays a pattern through Core Haptics. Android plays it as a waveform
/// of amplitudes, without sharpness, a tap as [HapticEvent.tapLength].
/// Events of intensity 0 are left out, so they play nothing anywhere.
///
/// A device without amplitude control (Android below 8, an Android phone
/// whose vibrator lacks it, an iPhone without Core Haptics) plays
/// [HapticPattern.toTaps] at its own strength: a continuous vibration, or a
/// run of them such as a wave, is one tap at its start, so a soft long wave
/// does not become a long buzz; taps keep their rhythm, and intensity and
/// sharpness are lost. An iPhone without Core Haptics then plays one system
/// vibration when the taps add up to 200 ms or more, otherwise one tap.
///
/// A device without a vibrator, and a platform haptic_kit does not support,
/// play nothing.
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
    (_) => switch (tap) {
      HapticTap.light => kit.Haptics.semantic(kit.SemanticHaptic.gestureStart),
      HapticTap.selection => kit.Haptics.semantic(
        kit.SemanticHaptic.segmentTick,
      ),
    },
  );

  @override
  Future<void> play(HapticPattern pattern) => _whenAble((device) async {
    // haptic_kit reads a waveform without amplitudes as off and on, starting
    // with off, so the pattern's own events would play the wrong parts.
    if (!device.hasAmplitudeControl) {
      final taps = pattern.toTaps();
      if (taps == null) return;
      return kit.Vibration.vibrateWaveform(timings: _onAndOff(taps.events));
    }
    final events = [
      for (final e in pattern.events)
        if (e.intensity > 0) e,
    ];
    if (events.isEmpty) return;
    final builder = kit.HapticPattern.builder();
    for (final e in events) {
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

  Future<void> _whenAble(
    Future<void> Function(kit.HapticCapabilities device) call,
  ) => _quietly(() async {
    if (!_enabled) return;
    final device = await kit.HapticSettings.capabilities;
    if (!device.hasVibrator || !_enabled) return;
    await call(device);
  });

  /// Off, on, off, on…: the gap before each event, then the event; events
  /// back to back make one on.
  static List<Duration> _onAndOff(List<HapticEvent> events) {
    final timings = <Duration>[];
    var free = Duration.zero;
    for (final e in events) {
      if (timings.isNotEmpty && e.at == free) {
        timings.last += e.end - e.at;
      } else {
        timings.addAll([e.at - free, e.end - e.at]);
      }
      free = e.end;
    }
    return timings;
  }

  // A haptic is never worth an error: one that cannot play is skipped.
  static Future<void> _quietly(Future<void> Function() call) async {
    try {
      await call();
    } on kit.VibrationException {
      return;
    }
  }
}
