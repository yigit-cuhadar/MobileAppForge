import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forge_haptics/forge_haptics.dart';
import 'package:haptic_kit/haptic_kit.dart' as kit;

const _channel = MethodChannel('dev.erykkruk/haptic_kit');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<MethodCall> calls;
  late bool hasVibrator;
  late bool hasAmplitudeControl;
  late bool fails;

  setUp(() {
    calls = [];
    hasVibrator = true;
    hasAmplitudeControl = true;
    fails = false;
    kit.HapticSettings.resetCapabilitiesCache();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, (call) async {
          if (call.method == 'capabilities.query') {
            return {
              'hasVibrator': hasVibrator,
              'hasAmplitudeControl': hasAmplitudeControl,
            };
          }
          calls.add(call);
          if (fails) throw PlatformException(code: 'native_error');
          return null;
        });
  });

  tearDown(
    () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, null),
  );

  List<String> methods() => calls.map((c) => c.method).toList();

  test('maps each tap to its haptic_kit call', () async {
    final player = KitHapticPlayer();
    for (final tap in HapticTap.values) {
      await player.tap(tap);
    }
    expect(calls.map((c) => '${c.method} ${c.arguments}'), [
      'haptic.semantic {type: gestureStart}',
      'haptic.semantic {type: segmentTick}',
    ]);
  });

  test('sends a pattern as timed events', () async {
    await KitHapticPlayer().play(
      HapticPattern([
        const HapticEvent(at: Duration.zero, intensity: 1, sharpness: 0.8),
        const HapticEvent(
          at: Duration(milliseconds: 40),
          intensity: 0.5,
          sharpness: 0.2,
          duration: Duration(milliseconds: 100),
        ),
      ]),
    );
    expect(methods(), ['pattern.play']);
    expect((calls.single.arguments as Map)['events'], [
      {
        'intensity': 1.0,
        'sharpness': 0.8,
        'durationMs': 0,
        'relativeTimeMs': 0,
      },
      {
        'intensity': 0.5,
        'sharpness': 0.2,
        'durationMs': 100,
        'relativeTimeMs': 40,
      },
    ]);
  });

  test('switched off, plays nothing and stops what runs', () async {
    final player = KitHapticPlayer()..enabled = false;
    await pumpEventQueue();
    expect(methods(), ['vibration.cancel']);

    await player.tap(HapticTap.light);
    await player.play(HapticPattern.buzz(const Duration(milliseconds: 10)));
    expect(methods(), ['vibration.cancel']);

    player.enabled = true;
    await player.tap(HapticTap.light);
    expect(methods(), ['vibration.cancel', 'haptic.semantic']);
  });

  test('plays nothing on a device without a vibrator', () async {
    hasVibrator = false;
    final player = KitHapticPlayer();
    await player.tap(HapticTap.selection);
    await player.play(HapticPattern.buzz(const Duration(milliseconds: 10)));
    expect(calls, isEmpty);
  });

  test('leaves out events of intensity 0', () async {
    final player = KitHapticPlayer();
    final pattern = HapticPattern([
      const HapticEvent(at: Duration.zero, intensity: 0, sharpness: 0.5),
      const HapticEvent(
        at: Duration(milliseconds: 20),
        intensity: 0.5,
        sharpness: 0.5,
      ),
    ]);
    await player.play(pattern.scaled(0));
    expect(calls, isEmpty);

    await player.play(pattern);
    expect((calls.single.arguments as Map)['events'], [
      {
        'intensity': 0.5,
        'sharpness': 0.5,
        'durationMs': 0,
        'relativeTimeMs': 20,
      },
    ]);
  });

  test('without amplitude control, plays the rhythm as taps', () async {
    hasAmplitudeControl = false;
    final player = KitHapticPlayer();
    await player.play(
      HapticPattern([
        const HapticEvent(at: Duration.zero, intensity: 1, sharpness: 1),
        const HapticEvent(
          at: Duration(milliseconds: 50),
          intensity: 0,
          sharpness: 1,
          duration: Duration(milliseconds: 30),
        ),
        const HapticEvent(
          at: Duration(milliseconds: 100),
          intensity: 0.3,
          sharpness: 1,
        ),
      ]).then(HapticPattern.wave(const Duration(milliseconds: 50))),
    );
    expect(methods(), ['vibration.waveform']);
    expect((calls.single.arguments as Map)['timingsMs'], [0, 20, 80, 40]);
  });

  test('a failing or missing platform throws nothing', () async {
    fails = true;
    final player = KitHapticPlayer();
    await player.tap(HapticTap.light);
    await player.play(HapticPattern.buzz(const Duration(milliseconds: 10)));
    await player.stop();
    expect(methods(), ['haptic.semantic', 'pattern.play', 'vibration.cancel']);

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, null);
    kit.HapticSettings.resetCapabilitiesCache();
    await player.tap(HapticTap.light);
    await player.play(HapticPattern.buzz(const Duration(milliseconds: 10)));
  });
}
