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
          at: _ms * 20,
          intensity: 0.5,
          sharpness: 0,
          duration: _ms * 30,
        ),
        _tap(50),
      ]);
      expect(p.length, _ms * 70);
    });

    test('a tap takes the tap length, so nothing starts inside it', () {
      expect(HapticEvent.tapLength, _ms * 20);
      expect(() => HapticPattern([_tap(0), _tap(10)]), throwsArgumentError);
      expect(() => HapticPattern([_tap(0), _tap(19)]), throwsArgumentError);
      expect(HapticPattern([_tap(0), _tap(20)]).length, _ms * 40);
    });

    test('rejects a negative duration or one under 1 ms', () {
      for (final duration in [-_ms, const Duration(microseconds: 500)]) {
        expect(
          () => HapticPattern([
            HapticEvent(
              at: Duration.zero,
              intensity: 1,
              sharpness: 1,
              duration: duration,
            ),
          ]),
          throwsArgumentError,
        );
      }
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

    test('wave rejects a length under 1 ms or a strength outside 0 to 1', () {
      expect(
        () => HapticPattern.wave(const Duration(microseconds: 500)),
        throwsArgumentError,
      );
      expect(
        () => HapticPattern.wave(_ms * 40, from: -0.1),
        throwsArgumentError,
      );
      expect(() => HapticPattern.wave(_ms * 40, to: 1.1), throwsArgumentError);
    });

    test('then starts the next pattern when this one ends', () {
      final p = HapticPattern.buzz(_ms * 100)
          .then(HapticPattern([_tap(0), _tap(30)]));
      expect(p.events.skip(1).map((e) => e.at), [_ms * 100, _ms * 130]);
      expect(p.length, _ms * 150);
    });

    test('scaled multiplies every intensity and keeps the rest', () {
      final p = HapticPattern([_tap(0), _tap(50, 0.5)]).scaled(0.4);
      expect(p.events, [_tap(0, 0.4), _tap(50, 0.2)]);
      expect(HapticPattern([_tap(0)]).scaled(0).events, [_tap(0, 0)]);
    });

    test('scaled rejects a strength outside 0 to 1', () {
      final p = HapticPattern([_tap(0, 0.1)]);
      expect(() => p.scaled(-0.5), throwsArgumentError);
      expect(() => p.scaled(2), throwsArgumentError);
    });

    test('equal events make equal patterns', () {
      expect(HapticPattern.buzz(_ms * 10), HapticPattern.buzz(_ms * 10));
      expect(HapticPattern.wave(_ms * 10), isNot(HapticPattern.buzz(_ms * 10)));
    });

    group('toTaps', () {
      HapticEvent hum(int at, int length, [double intensity = 0.5]) =>
          HapticEvent(
            at: _ms * at,
            intensity: intensity,
            sharpness: 0.5,
            duration: _ms * length,
          );

      test('turns a wave into one tap at its start', () {
        final wave = HapticPattern.wave(_ms * 1700, sharpness: 0.5);
        final first = wave.events.first.intensity;
        expect(wave.toTaps()!.events, [_tap(0, first)]);
      });

      test('keeps taps as they are', () {
        final p = HapticPattern([_tap(0), _tap(20, 0.3), _tap(100, 0.7)]);
        expect(p.toTaps(), p);
      });

      test('keeps the timing of a then sequence', () {
        final p = HapticPattern([_tap(0)])
            .then(HapticPattern.wave(_ms * 100, sharpness: 0.5))
            .then(HapticPattern([_tap(30, 0.4)]))
            .then(HapticPattern([hum(0, 50)]));
        final wave = p.events[1].intensity;
        expect(p.toTaps()!.events, [
          _tap(0),
          _tap(20, wave),
          _tap(150, 0.4),
          _tap(170, 0.5),
        ]);
      });

      test('a continuous event of intensity 0 plays nothing', () {
        expect(HapticPattern([hum(0, 100, 0)]).toTaps(), isNull);
        expect(HapticPattern([hum(0, 100, 0), _tap(100)]).toTaps()!.events, [
          _tap(100),
        ]);
      });

      test('leaves out an event that starts inside a tap it made', () {
        expect(HapticPattern([hum(0, 5), _tap(10)]).toTaps()!.events, [
          _tap(0, 0.5),
        ]);
      });
    });
  });
}
