import 'package:flutter_test/flutter_test.dart';
import 'package:forge_haptics/forge_haptics.dart';

const _ms = Duration(milliseconds: 1);

HapticEvent _tap(int at, [double intensity = 1]) =>
    HapticEvent(at: _ms * at, intensity: intensity, sharpness: 0.5);

void main() {
  group('HapticPattern', () {
    test('keeps events in order without overlap', () {
      final p = HapticPattern([
        _tap(0),
        HapticEvent(
          at: _ms * 10,
          intensity: 0.5,
          sharpness: 0,
          duration: _ms * 30,
        ),
        _tap(40),
      ]);
      expect(p.length, _ms * 40);
    });

    test('rejects an empty, unordered, overlapping or out-of-range one', () {
      expect(() => HapticPattern([]), throwsArgumentError);
      expect(() => HapticPattern([_tap(10), _tap(5)]), throwsArgumentError);
      expect(
        () => HapticPattern([
          HapticEvent(
            at: Duration.zero,
            intensity: 1,
            sharpness: 1,
            duration: _ms * 20,
          ),
          _tap(10),
        ]),
        throwsArgumentError,
      );
      expect(() => HapticPattern([_tap(0, 1.2)]), throwsArgumentError);
      expect(
        () => HapticPattern([
          const HapticEvent(at: Duration.zero, intensity: 1, sharpness: -0.1),
        ]),
        throwsArgumentError,
      );
    });

    test('buzz is one sharp continuous event at full strength', () {
      expect(HapticPattern.buzz(_ms * 600).events, [
        HapticEvent(
          at: Duration.zero,
          intensity: 1,
          sharpness: 1,
          duration: _ms * 600,
        ),
      ]);
    });

    test('wave steps back to back at the midpoint strength', () {
      final events = HapticPattern.wave(_ms * 50).events;
      expect(events.map((e) => e.at), [_ms * 0, _ms * 20, _ms * 40]);
      expect(events.map((e) => e.duration), [_ms * 20, _ms * 20, _ms * 10]);
      expect(events[0].intensity, closeTo(0.2, 1e-9));
      expect(events[1].intensity, closeTo(0.6, 1e-9));
      expect(events[2].intensity, closeTo(0.9, 1e-9));
      expect(events.every((e) => e.sharpness == 0.2), isTrue);
    });

    test('wave falls when asked', () {
      final events = HapticPattern.wave(
        _ms * 40,
        from: 1,
        to: 0,
        sharpness: 0.6,
      ).events;
      expect(events.map((e) => e.intensity), [0.75, 0.25]);
      expect(events.every((e) => e.sharpness == 0.6), isTrue);
    });

    test('then starts the next pattern when this one ends', () {
      final p = HapticPattern.buzz(_ms * 100)
          .then(HapticPattern([_tap(0), _tap(30)]));
      expect(p.events.skip(1).map((e) => e.at), [_ms * 100, _ms * 130]);
      expect(p.length, _ms * 130);
    });

    test('scaled multiplies every intensity and keeps the rest', () {
      final p = HapticPattern([_tap(0), _tap(50, 0.5)]).scaled(0.4);
      expect(p.events, [_tap(0, 0.4), _tap(50, 0.2)]);
    });

    test('equal events make equal patterns', () {
      expect(HapticPattern.buzz(_ms * 10), HapticPattern.buzz(_ms * 10));
      expect(HapticPattern.wave(_ms * 10), isNot(HapticPattern.buzz(_ms * 10)));
    });
  });
}
