import 'package:forge_sleep/forge_sleep.dart';
import 'package:test/test.dart';

const _start =
    '{"type":"start","version":1,"startedAt":"2026-12-05T23:12:04.120+03:00",'
    '"epochSeconds":30,"platform":"ios","device":"iPhone18,3","battery":0.83,'
    '"charging":true}';
const _epoch0 =
    '{"type":"epoch","i":0,"activity":0.0123,"moves":0,"levelMean":-62.4,'
    '"levelPeak":-48.1}';
const _epoch1 =
    '{"type":"epoch","i":1,"activity":2,"moves":3,"levelMean":-60,'
    '"levelPeak":-40}';
const _gap = '{"type":"gap","fromI":120,"toI":131,"reason":"interruption"}';
const _snore =
    '{"type":"event","at":1234.5,"seconds":11.0,"kind":"snoring",'
    '"label":"snoring","confidence":0.83,"peak":-31.2,'
    '"clip":"night-20261205-231204-e003.m4a","model":"apple-sound-v1"}';
const _noise =
    '{"type":"event","at":20,"seconds":2,"kind":"noise","label":null,'
    '"confidence":null,"peak":-20,"clip":null}';
const _end =
    '{"type":"end","i":960,"reason":"stopped","offset":"+02:00",'
    '"battery":0.61,"charging":true}';

NightLog _parse(List<String> lines) => NightLog.parse(lines.join('\n'));

void main() {
  test('reads the mark of an epoch the app played in', () {
    final log = _parse([
      _start,
      _epoch0,
      _epoch1.replaceFirst('}', ',"playing":true}'),
      _end,
    ]);
    expect([for (final e in log.epochs) e.playing], [false, true]);
  });

  test("only an epoch with the microphone and without the app's sounds has "
      "the room's level", () {
    NightEpoch epoch(double level, {bool playing = false}) => NightEpoch(
      i: 0,
      activity: 0,
      moves: 0,
      levelMean: level,
      levelPeak: level,
      playing: playing,
    );
    expect(epoch(-62.4).roomLevel, -62.4);
    expect(epoch(-62.4, playing: true).roomLevel, isNull);
    expect(epoch(-120).roomLevel, isNull);
  });

  test('reads every line type', () {
    final log = _parse([_start, _epoch0, _epoch1, _gap, _snore, _noise, _end]);
    expect(log.startedAt, DateTime.utc(2026, 12, 5, 20, 12, 4, 120));
    expect(log.offset, const Duration(hours: 3));
    expect(log.platform, 'ios');
    expect(log.device, 'iPhone18,3');
    expect(log.battery, 0.83);
    expect(log.charging, true);
    expect(log.epochs, const [
      NightEpoch(
        i: 0,
        activity: 0.0123,
        moves: 0,
        levelMean: -62.4,
        levelPeak: -48.1,
      ),
      NightEpoch(i: 1, activity: 2, moves: 3, levelMean: -60, levelPeak: -40),
    ]);
    expect(log.gaps, const [
      NightGap(fromI: 120, toI: 131, reason: 'interruption'),
    ]);
    expect(log.events, const [
      SoundEvent(
        at: 1234.5,
        seconds: 11,
        kind: 'snoring',
        label: 'snoring',
        confidence: 0.83,
        peak: -31.2,
        clip: 'night-20261205-231204-e003.m4a',
        model: 'apple-sound-v1',
      ),
      // Written before events recorded their model.
      SoundEvent(
        at: 20,
        seconds: 2,
        kind: 'noise',
        label: null,
        confidence: null,
        peak: -20,
        clip: null,
      ),
    ]);
    expect(
      log.end,
      const NightEnd(
        i: 960,
        reason: NightEndReason.stopped,
        offset: Duration(hours: 2),
        battery: 0.61,
        charging: true,
      ),
    );
  });

  test('keeps a negative offset and reads null battery fields', () {
    final log = _parse([
      '{"type":"start","version":1,"startedAt":"2026-12-05T22:00:00.000-05:30",'
          '"epochSeconds":30,"platform":"android","device":"x","battery":null,'
          '"charging":null}',
    ]);
    expect(log.startedAt, DateTime.utc(2026, 12, 6, 3, 30));
    expect(log.offset, const Duration(hours: -5, minutes: -30));
    expect(log.battery, isNull);
    expect(log.charging, isNull);
  });

  test('an end without an offset takes the start\'s', () {
    final log = _parse([
      _start,
      '{"type":"end","i":0,"reason":"stopped","battery":null,"charging":null}',
    ]);
    expect(log.end!.offset, const Duration(hours: 3));
    expect(log.wakeOffset, const Duration(hours: 3));
    expect(_parse([_start, _end]).wakeOffset, const Duration(hours: 2));
    expect(_parse([_start]).wakeOffset, const Duration(hours: 3));
  });

  test('ignores unknown types and blank lines', () {
    final log = _parse([_start, '{"type":"tag","x":1}', '', _epoch0, _end]);
    expect(log.epochs, hasLength(1));
  });

  test('ignores a cut last line', () {
    final log = _parse([_start, _epoch0, '{"type":"epoch","i":1,"acti']);
    expect(log.epochs, hasLength(1));
    expect(log.end, isNull);
  });

  test('refuses a last line that is JSON but breaks a rule', () {
    expect(
      () => _parse([_start, _epoch0, _end.replaceFirst('stopped', 'gone')]),
      throwsFormatException,
    );
    expect(() => _parse([_start, _epoch1, _epoch0]), throwsFormatException);
    expect(
      () => _parse([_start, _epoch0, '{"type":"epoch","i":1}']),
      throwsFormatException,
    );
    expect(
      () => _parse([_start, _end.replaceFirst('+02:00', '2h')]),
      throwsFormatException,
    );
  });

  test('refuses a malformed line before the last', () {
    expect(
      () => _parse([_start, '{"type":"epoch","i":1,"acti', _end]),
      throwsFormatException,
    );
    expect(
      () => _parse([_start, '{"type":"epoch","i":0}', _end]),
      throwsFormatException,
    );
    expect(
      () => _parse([_start, _epoch1, _epoch0, _end]),
      throwsFormatException,
    );
  });

  test('refuses a missing or second start and another version', () {
    expect(() => _parse([_epoch0, _end]), throwsFormatException);
    expect(() => _parse([]), throwsFormatException);
    expect(() => _parse([_start, _start, _end]), throwsFormatException);
    expect(
      () => _parse([_start.replaceFirst('"version":1', '"version":2'), _end]),
      throwsFormatException,
    );
    expect(
      () => _parse([_start.replaceFirst('+03:00', ''), _end]),
      throwsFormatException,
    );
  });

  group('interrupted', () {
    test('not when ended cleanly without gaps', () {
      expect(_parse([_start, _epoch0, _end]).interrupted, isFalse);
    });
    test('when the end is missing', () {
      expect(_parse([_start, _epoch0]).interrupted, isTrue);
    });
    test('when recovery ended it', () {
      final log = _parse([
        _start,
        _epoch0,
        '{"type":"end","i":1,"reason":"interrupted","offset":"+03:00",'
            '"battery":null,"charging":null}',
      ]);
      expect(log.end!.reason, NightEndReason.interrupted);
      expect(log.interrupted, isTrue);
    });
    test('when a gap lost epochs', () {
      expect(_parse([_start, _epoch0, _gap, _end]).interrupted, isTrue);
    });
  });
}
