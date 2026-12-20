import 'dart:async';
import 'dart:math';

import 'package:clock/clock.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forge_core/forge_core.dart';
import 'package:forge_soundscape/forge_soundscape.dart';
import 'package:forge_soundscape/src/schedule.dart';

import 'fakes.dart';

const _s = Duration(seconds: 1);
const _m = Duration(minutes: 1);

final _rain = LoopLayer('rain', takes: const ['rain1', 'rain2', 'rain3']);
final _fan = LoopLayer('fan', takes: const ['fan1']);
final _thunder = ScatterLayer(
  'thunder',
  shots: [for (var i = 1; i <= 12; i++) 'thunder$i'],
  minGap: _s * 20,
  maxGap: _s * 90,
);

/// The gains of the timer's fade from 1, step by step.
final _fadeGains = [for (var k = 1; k <= 6; k++) pow(1 - k / 6, 2)];

void main() {
  late FakeSession session;
  late FakeAudio audio;
  late SoundscapeEngine engine;
  late List<SoundscapeState> states;

  /// Runs [body] in fake time with a fresh engine.
  void run(void Function(FakeAsync async) body) => fakeAsync((async) {
    session = FakeSession();
    audio = FakeAudio(session);
    engine = SoundscapeEngine.withAudio(
      audio,
      session: session,
      random: Random(11),
    );
    states = [];
    engine.states.listen(states.add);
    body(async);
    engine.dispose();
    async.flushMicrotasks();
  });

  /// Runs [call] and returns its result once settled.
  T? settle<T>(FakeAsync async, Future<T> call) {
    T? result;
    call.then((r) => result = r);
    async.flushMicrotasks();
    return result;
  }

  Result<void>? play(FakeAsync async, List<MixLayer> mix) =>
      settle(async, engine.play(mix));

  group('play', () {
    test('activates the session, starts the audio and fades layers in', () {
      run((async) {
        final result = play(async, [MixLayer(_rain, 0.6), MixLayer(_fan, 0.3)]);

        expect(result, isA<Ok<void>>());
        expect(audio.calls, ['activate', 'start']);
        expect(audio.loaded, ['rain1', 'rain2', 'rain3', 'fan1']);
        expect(audio.buses, hasLength(2));
        expect(audio.buses[0].fades, [(0.6, layerFade)]);
        expect(audio.buses[1].fades, [(0.3, layerFade)]);
        final take = audio.buses[0].voices.single;
        expect(take.looping, isTrue);
        expect(take.volume, 1);
        expect(engine.state.status, SoundscapeStatus.playing);
        expect(engine.state.mix, [MixLayer(_rain, 0.6), MixLayer(_fan, 0.3)]);
        expect(engine.state.endsAt, isNull);
        expect(states, [engine.state]);
      });
    });

    test('streams loop takes and loads one-shots into memory', () {
      run((async) {
        play(async, [MixLayer(_rain, 0.6), MixLayer(_thunder, 0.5)]);

        expect(audio.loaded, [..._rain.takes, ..._thunder.shots]);
        expect(audio.streamed, _rain.takes.toSet());
      });
    });

    test('changes a playing mix without stopping it', () {
      run((async) {
        play(async, [MixLayer(_rain, 0.6), MixLayer(_fan, 0.3)]);
        final rain = audio.buses[0];
        final fan = audio.buses[1];

        play(async, [MixLayer(_rain, 0.8), MixLayer(_thunder, 0.5)]);

        expect(audio.calls, ['activate', 'start']);
        expect(audio.loads.where((a) => a.startsWith('rain')), hasLength(3));
        expect(rain.fades.last, (0.8, volumeGlide));
        expect(rain.closed, isFalse);
        expect(fan.fades.last, (0.0, layerFade));
        expect(audio.buses[2].fades, [(0.5, layerFade)]);
        expect(fan.closed, isFalse);
        expect(audio.loaded, contains('fan1'));

        async.elapse(layerFade);
        expect(fan.closed, isTrue);
        expect(audio.loaded, isNot(contains('fan1')));
        expect(engine.state.mix, [
          MixLayer(_rain, 0.8),
          MixLayer(_thunder, 0.5),
        ]);
      });
    });

    test('restarts a layer whose definition changed', () {
      run((async) {
        play(async, [MixLayer(_fan, 0.3)]);
        final old = audio.buses.single;

        play(async, [
          MixLayer(LoopLayer('fan', takes: const ['fan2']), 0.3),
        ]);

        expect(old.fades.last.$1, 0);
        expect(audio.buses.last.voices.single.path, 'fan2');
        async.elapse(layerFade);
        expect(audio.loaded, ['fan2']);
      });
    });

    test('changes nothing when a file does not load', () {
      run((async) {
        play(async, [MixLayer(_fan, 0.3)]);
        audio.failing.add('rain2');

        final result = play(async, [MixLayer(_fan, 0.5), MixLayer(_rain, 1)]);

        expect((result! as Err<void>).failure, isA<NotFoundFailure>());
        expect(audio.loaded, ['fan1']);
        expect(audio.buses, hasLength(1));
        expect(audio.buses.single.fades, hasLength(1));
        expect(engine.state.mix, [MixLayer(_fan, 0.3)]);
        expect(engine.state.status, SoundscapeStatus.playing);
      });
    });

    test('reports a file that does not decode as an unknown failure', () {
      run((async) {
        play(async, [MixLayer(_fan, 0.3)]);
        audio.corrupt.add('rain2');

        final result = play(async, [MixLayer(_fan, 0.5), MixLayer(_rain, 1)]);

        expect((result! as Err<void>).failure, isA<UnknownFailure>());
        expect(audio.loaded, ['fan1']);
        expect(engine.state.mix, [MixLayer(_fan, 0.3)]);
      });
    });

    test('unloads the layers that loaded when another does not', () {
      run((async) {
        audio.failing.add('thunder7');

        final result = play(async, [
          MixLayer(_rain, 1),
          MixLayer(_fan, 1),
          MixLayer(_thunder, 1),
        ]);

        expect(result, isA<Err<void>>());
        expect(audio.loads, hasLength(16));
        expect(audio.loaded, isEmpty);
        expect(audio.buses, isEmpty);
      });
    });

    test('changes nothing when a layer does not start', () {
      run((async) {
        play(async, [MixLayer(_fan, 0.3)]);
        final fan = audio.buses.single;
        audio.openBusFailsAfter = 1;

        final result = play(async, [MixLayer(_rain, 1), MixLayer(_thunder, 1)]);

        expect(result, isA<Err<void>>());
        expect(fan.fades, hasLength(1));
        expect(fan.closed, isFalse);
        expect(audio.openBuses, [fan]);
        expect(audio.loaded, ['fan1']);
        expect(engine.state.mix, [MixLayer(_fan, 0.3)]);
        async.elapse(_m * 10);
        expect(audio.buses[1].voices, hasLength(1));
      });
    });

    test('releases the session when the first mix does not load', () {
      run((async) {
        audio.failing.add('fan1');

        final result = play(async, [MixLayer(_fan, 0.3)]);

        expect(result, isA<Err<void>>());
        expect(audio.calls, ['activate', 'start', 'idle', 'deactivate']);
        expect(engine.state.status, SoundscapeStatus.stopped);
      });
    });

    test('fails when the session does not activate', () {
      run((async) {
        session.failActivate = StateError('busy');

        expect(play(async, [MixLayer(_fan, 0.3)]), isA<Err<void>>());
        expect(audio.running, isFalse);
        expect(audio.loads, isEmpty);
      });
    });

    test('refuses a mix with a layer twice', () {
      run((async) {
        final result = play(async, [MixLayer(_fan, 0.3), MixLayer(_fan, 1)]);

        expect(result?.failureOrNull, isA<ValidationFailure>());
        expect(audio.calls, isEmpty);
      });
    });
  });

  group('shared files', () {
    test('a layer removed and added back within its fade keeps its files', () {
      run((async) {
        play(async, [MixLayer(_rain, 1)]);
        settle(async, engine.remove('rain'));
        async.elapse(layerFade ~/ 2);

        expect(settle(async, engine.add(MixLayer(_rain, 1))), isA<Ok<void>>());
        async.elapse(layerFade);

        expect(audio.buses[0].closed, isTrue);
        expect(audio.buses[1].closed, isFalse);
        expect(audio.loaded, ['rain1', 'rain2', 'rain3']);
        async.elapse(_m * 5);
        expect(audio.buses[1].voices.length, greaterThan(5));

        settle(async, engine.stop());
        async.elapse(_s);
        expect(audio.loaded, isEmpty);
      });
    });

    test('switching themes back and forth keeps the files in use', () {
      run((async) {
        final a = [MixLayer(_rain, 1), MixLayer(_fan, 1)];
        final b = [MixLayer(_thunder, 1)];
        play(async, a);
        play(async, b);
        play(async, a);
        async.elapse(layerFade);

        expect(audio.loaded.toSet(), {'rain1', 'rain2', 'rain3', 'fan1'});
        expect(audio.openBuses, hasLength(2));
      });
    });

    test('two layers on one file share it until both are gone', () {
      run((async) {
        final hum = LoopLayer('hum', takes: const ['fan1']);
        play(async, [MixLayer(_fan, 1), MixLayer(hum, 1)]);
        expect(audio.loads, ['fan1']);

        settle(async, engine.remove('fan'));
        async.elapse(layerFade);
        expect(audio.loaded, ['fan1']);

        settle(async, engine.remove('hum'));
        async.elapse(layerFade);
        expect(audio.loaded, isEmpty);
      });
    });
  });

  group('a loop layer', () {
    test('crossfades with equal power to another take at a random point', () {
      run((async) {
        play(async, [MixLayer(_rain, 1)]);
        final bus = audio.buses.single;

        async.elapse(_m * 10);

        final voices = bus.voices;
        expect(voices.length, greaterThan(20));
        const step = Duration(milliseconds: 1250);
        for (var i = 1; i < voices.length - 1; i++) {
          final before = voices[i - 1];
          final next = voices[i];
          expect(next.path, isNot(before.path));
          expect(next.looping, isTrue);
          expect(next.fades.first.$1, closeTo(sin(pi / 8), 1e-9));
          expect(next.fades.first.$2, step);
          expect(next.fades[3], (1.0, step));
          expect(before.fades.last, (0.0, step));
          expect(
            before.fades[before.fades.length - 3].$1,
            closeTo(cos(pi / 4), 1e-9),
          );
          expect(before.stoppedAfter, maxCrossfade);
          final heard = next.at.difference(before.at);
          // Fade-in (none for the first), hold, then the crossfade starts.
          expect(heard, lessThanOrEqualTo(_s * 25));
          expect(heard, greaterThanOrEqualTo(_s * 7.5));
        }
        expect(voices.map((v) => v.startAt).toSet().length, voices.length);
      });
    });

    test('with one take, loops it', () {
      run((async) {
        play(async, [MixLayer(_fan, 1)]);
        async.elapse(_m * 10);
        expect(audio.buses.single.voices, hasLength(1));
      });
    });

    test('tries again when the audio engine refuses a crossfade', () {
      run((async) {
        play(async, [MixLayer(_rain, 1)]);
        final bus = audio.buses.single;
        audio.failPlay = true;
        async.elapse(_m);
        expect(bus.voices, hasLength(1));

        audio.failPlay = false;
        async.elapse(_s * 5);
        expect(bus.voices, hasLength(2));
        async.elapse(_m * 5);
        expect(bus.voices.length, greaterThan(10));
      });
    });
  });

  group('a scatter layer', () {
    test('plays shots at random gaps, volumes and pans', () {
      run((async) {
        final start = clock.now();
        play(async, [MixLayer(_thunder, 1)]);
        final bus = audio.buses.single;

        async.elapse(_m * 60);

        final shots = bus.voices;
        expect(shots.length, greaterThan(30));
        expect(shots.first.at.difference(start), lessThanOrEqualTo(_s * 20));
        for (var i = 1; i < shots.length; i++) {
          expect(shots[i].path, isNot(shots[i - 1].path));
          final gap = shots[i].at.difference(shots[i - 1].at);
          expect(gap, greaterThanOrEqualTo(_s * 20));
          expect(gap, lessThanOrEqualTo(_s * 90));
        }
        expect(shots.every((s) => !s.looping), isTrue);
        expect(shots.map((s) => s.volume).toSet().length, greaterThan(1));
        expect(shots.map((s) => s.pan).toSet().length, greaterThan(1));
      });
    });

    test('goes on after the audio engine refuses a shot', () {
      run((async) {
        play(async, [MixLayer(_thunder, 1)]);
        audio.failPlay = true;
        async.elapse(_m * 5);
        expect(audio.buses.single.voices, isEmpty);

        audio.failPlay = false;
        async.elapse(_m * 5);
        expect(audio.buses.single.voices, isNotEmpty);
      });
    });

    test('stops scheduling when removed', () {
      run((async) {
        play(async, [MixLayer(_thunder, 1)]);
        settle(async, engine.remove('thunder'));
        final count = audio.buses.single.voices.length;

        async.elapse(_m * 10);

        expect(audio.buses.single.voices, hasLength(count));
        expect(audio.buses.single.closed, isTrue);
      });
    });

    test('plays its shots apart by its gap scale', () {
      run((async) {
        play(async, [MixLayer(_thunder, 1, gapScale: 4)]);
        async.elapse(_m * 120);

        final shots = audio.buses.single.voices;
        expect(shots.length, greaterThan(10));
        for (var i = 1; i < shots.length; i++) {
          final gap = shots[i].at.difference(shots[i - 1].at);
          expect(gap, greaterThanOrEqualTo(_s * 80));
          expect(gap, lessThanOrEqualTo(_s * 360));
        }
      });
    });

    test('rescales the waiting shot when its gap scale changes', () {
      run((async) {
        play(async, [MixLayer(_thunder, 1, gapScale: 10)]);
        final bus = audio.buses.single;
        while (bus.voices.isEmpty) {
          async.elapse(_s);
        }
        final last = bus.voices.single;

        // A drag through many values plays no shot for any of them.
        for (final scale in [8.0, 5.0, 2.0, 1.0]) {
          expect(
            settle(async, engine.setGapScale('thunder', scale)),
            isA<Ok<void>>(),
          );
          async.elapse(_s);
        }
        expect(bus.voices, [last]);
        expect(engine.state.mix, [MixLayer(_thunder, 1, gapScale: 1)]);

        // The 200 to 900 s wait left is now a tenth: the shot it led to
        // plays within 90 s, and still 20 s or more after the last.
        async.elapse(_s * 86);
        expect(bus.voices, hasLength(2));
        final next = bus.voices[1];
        expect(next.path, isNot(last.path));
        expect(next.at.difference(last.at), greaterThanOrEqualTo(_s * 20));
      });
    });

    test('keeps the waiting shot clear of the last one', () {
      run((async) {
        play(async, [MixLayer(_thunder, 1, gapScale: 10)]);
        final bus = audio.buses.single;
        while (bus.voices.isEmpty) {
          async.elapse(_s);
        }
        final last = bus.voices.single;

        settle(async, engine.setGapScale('thunder', 0.1));
        async.elapse(_m * 2);

        final next = bus.voices[1];
        expect(next.at.difference(last.at), greaterThanOrEqualTo(_s * 2));
        for (var i = 2; i < bus.voices.length; i++) {
          final gap = bus.voices[i].at.difference(bus.voices[i - 1].at);
          expect(gap, greaterThanOrEqualTo(_s * 2));
          expect(gap, lessThanOrEqualTo(_s * 9));
        }
      });
    });

    test('takes a new gap scale from play without starting again', () {
      run((async) {
        play(async, [MixLayer(_thunder, 1)]);
        async.elapse(_m * 5);
        final bus = audio.buses.single;
        final count = bus.voices.length;

        play(async, [MixLayer(_thunder, 1, gapScale: 0.1)]);
        async.elapse(_m * 2);

        expect(audio.buses, [bus]);
        expect(bus.closed, isFalse);
        expect(audio.loads, hasLength(12));
        expect(bus.voices.length, greaterThan(count + 10));
        expect(engine.state.mix, [MixLayer(_thunder, 1, gapScale: 0.1)]);
      });
    });

    test('refuses gaps that are not a positive range', () {
      expect(
        () => ScatterLayer('x', shots: const ['a'], minGap: _s, maxGap: _s * 0),
        throwsArgumentError,
      );
      expect(
        () => ScatterLayer(
          'x',
          shots: const ['a'],
          minGap: Duration.zero,
          maxGap: Duration.zero,
        ),
        throwsArgumentError,
      );
    });
  });

  group('editing the mix', () {
    test('while playing is heard at once', () {
      run((async) {
        play(async, [MixLayer(_rain, 0.5)]);

        expect(settle(async, engine.setVolume('rain', 0.2)), isA<Ok<void>>());
        settle(async, engine.add(MixLayer(_fan, 0.4)));
        expect(settle(async, engine.remove('rain')), isA<Ok<void>>());

        final rain = audio.buses[0];
        expect(rain.fades[1], (0.2, volumeGlide));
        expect(rain.fades.last, (0.0, layerFade));
        expect(audio.buses[1].fades, [(0.4, layerFade)]);
        expect(engine.state.mix, [MixLayer(_fan, 0.4)]);
      });
    });

    test('while stopped only changes the mix', () {
      run((async) {
        engine.add(MixLayer(_rain, 0.5));
        engine.add(MixLayer(_fan, 0.5));
        engine.setVolume('fan', 0.9);
        engine.remove('rain');
        async.flushMicrotasks();

        expect(engine.state.mix, [MixLayer(_fan, 0.9)]);
        expect(engine.state.status, SoundscapeStatus.stopped);
        expect(audio.calls, isEmpty);
        expect(audio.loads, isEmpty);
      });
    });

    test('a gap scale leaves a loop layer and an unknown id alone', () {
      run((async) {
        play(async, [MixLayer(_rain, 1)]);
        async.elapse(_m);
        final voices = audio.buses.single.voices.length;
        final fades = audio.buses.single.fades.length;

        expect(settle(async, engine.setGapScale('rain', 3)), isA<Ok<void>>());
        expect(settle(async, engine.setGapScale('wind', 3)), isA<Ok<void>>());
        play(async, [MixLayer(_rain, 1, gapScale: 0.5)]);

        expect(audio.buses, hasLength(1));
        expect(audio.buses.single.voices, hasLength(voices));
        expect(audio.buses.single.fades.length, fades + 1);
        expect(engine.state.mix, [MixLayer(_rain, 1, gapScale: 0.5)]);
      });
    });

    test('refuses a gap scale not above zero', () {
      run((async) {
        play(async, [MixLayer(_thunder, 0.5)]);
        expect(
          settle(async, engine.setGapScale('thunder', 0)),
          isA<Err<void>>(),
        );
        expect(engine.state.mix, [MixLayer(_thunder, 0.5)]);
      });
    });

    test('refuses a volume out of range', () {
      run((async) {
        play(async, [MixLayer(_fan, 0.5)]);
        expect(settle(async, engine.setVolume('fan', 1.5)), isA<Err<void>>());
        expect(engine.state.mix, [MixLayer(_fan, 0.5)]);
      });
    });
  });

  group('the level', () {
    test('scales the playing layers and the ones started after', () {
      run((async) {
        play(async, [MixLayer(_rain, 0.5)]);

        expect(settle(async, engine.setLevel(2)), isA<Ok<void>>());
        settle(async, engine.add(MixLayer(_fan, 0.4)));

        expect(audio.buses[0].fades.last, (1.0, volumeGlide));
        expect(audio.buses[1].fades, [(0.8, layerFade)]);
      });
    });

    test('holds through a stop and scales the timer\'s fade', () {
      run((async) {
        settle(async, engine.setLevel(2));
        engine.setTimer(_m * 15);
        play(async, [MixLayer(_rain, 0.5)]);
        final rain = audio.buses[0];
        expect(rain.fades, [(1.0, layerFade)]);

        async.elapse(_m * 15 - _s);
        expect(rain.fades.skip(1), [for (final g in _fadeGains) (g, _s * 5)]);
      });
    });

    test('refuses a level of zero or less', () {
      run((async) {
        expect(settle(async, engine.setLevel(0)), isA<Err<void>>());
      });
    });
  });

  group('the timer', () {
    test('fades out over its last 30 seconds, then stops', () {
      run((async) {
        engine.setTimer(_m * 15);
        play(async, [MixLayer(_rain, 1), MixLayer(_thunder, 0.5)]);
        expect(engine.state.endsAt, clock.now().add(_m * 15));
        final rain = audio.buses[0];
        final thunder = audio.buses[1];

        async.elapse(_m * 15 - _s * 31);
        expect(engine.state.status, SoundscapeStatus.playing);
        expect(rain.fades, [(1.0, layerFade)]);

        async.elapse(_s);
        expect(engine.state.status, SoundscapeStatus.fadingOut);
        async.elapse(_s * 29);
        expect(rain.fades.skip(1), [for (final g in _fadeGains) (g, _s * 5)]);
        expect(thunder.fades.skip(1), [
          for (final g in _fadeGains) (g * 0.5, _s * 5),
        ]);
        expect(engine.state.status, SoundscapeStatus.fadingOut);

        async.elapse(_s);
        expect(engine.state.status, SoundscapeStatus.stopped);
        expect(engine.state.endsAt, isNull);
        expect(engine.state.timer, _m * 15);
        expect(engine.state.mix, hasLength(2));
        expect(audio.openBuses, isEmpty);
        expect(audio.loaded, isEmpty);
        expect(audio.calls.skip(2), ['idle', 'deactivate']);
      });
    });

    test('shorter than the fade fades over its whole length', () {
      run((async) {
        engine.setTimer(_s * 12);
        play(async, [MixLayer(_fan, 1)]);

        expect(engine.state.status, SoundscapeStatus.fadingOut);
        expect(audio.buses.single.fades[1].$2, _s * 2);
        async.elapse(_s * 12);
        expect(engine.state.status, SoundscapeStatus.stopped);
      });
    });

    test('set while playing counts from now; none plays on', () {
      run((async) {
        play(async, [MixLayer(_fan, 1)]);
        async.elapse(_m * 5);
        engine.setTimer(_m * 10);
        async.flushMicrotasks();
        expect(engine.state.endsAt, clock.now().add(_m * 10));

        engine.setTimer(null);
        async.flushMicrotasks();
        expect(engine.state.endsAt, isNull);
        async.elapse(const Duration(hours: 10));
        expect(engine.state.status, SoundscapeStatus.playing);
      });
    });

    test('refuses a negative length', () {
      run((async) {
        final result = settle(async, engine.setTimer(-_s));
        expect(result?.failureOrNull, isA<ValidationFailure>());
        expect(engine.state.timer, isNull);
      });
    });

    test('set again during its fade brings the volume back', () {
      run((async) {
        engine.setTimer(_m);
        play(async, [MixLayer(_fan, 0.8)]);
        final bus = audio.buses.single;
        async.elapse(_s * 45);
        expect(engine.state.status, SoundscapeStatus.fadingOut);
        expect(bus.volume, lessThan(0.8));

        engine.setTimer(_m * 30);
        async.flushMicrotasks();
        expect(engine.state.status, SoundscapeStatus.playing);
        expect(bus.fades.last, (0.8, layerFade));

        async.elapse(_m);
        expect(bus.volume, 0.8);
        async.elapse(_m * 28);
        expect(bus.volume, 0.8);
        expect(engine.state.status, SoundscapeStatus.playing);
        async.elapse(_m);
        expect(engine.state.status, SoundscapeStatus.stopped);
      });
    });

    test('a mix played during its fade brings the volume back', () {
      run((async) {
        engine.setTimer(_m);
        play(async, [MixLayer(_fan, 1)]);
        async.elapse(_s * 45);

        play(async, [MixLayer(_fan, 1), MixLayer(_rain, 1)]);

        expect(engine.state.status, SoundscapeStatus.playing);
        expect(audio.buses[0].fades.last, (1.0, layerFade));
        expect(engine.state.endsAt, clock.now().add(_m));
        async.elapse(_s * 29);
        expect(audio.buses[0].volume, 1);
        expect(audio.buses[1].volume, 1);
      });
    });

    test('editing the mix during its fade does not stop it', () {
      run((async) {
        engine.setTimer(_m);
        play(async, [MixLayer(_fan, 1)]);
        async.elapse(_s * 45);

        settle(async, engine.add(MixLayer(_rain, 1)));
        settle(async, engine.setVolume('fan', 0.5));
        settle(async, engine.remove('rain'));

        expect(engine.state.status, SoundscapeStatus.fadingOut);
        expect(audio.buses[1].fades.first.$1, lessThan(1));
        async.elapse(_s * 15);
        expect(engine.state.status, SoundscapeStatus.stopped);
      });
    });

    test('a later fade is not ended by an earlier one', () {
      run((async) {
        engine.setTimer(_m);
        play(async, [MixLayer(_fan, 1)]);
        async.elapse(_s * 59);
        // While a play waits on a file, the fade's last step ends and
        // queues its stop behind a shorter timer, which fades at once.
        final held = audio.held['rain1'] = Completer<void>();
        engine.play([MixLayer(_fan, 1), MixLayer(_rain, 1)]);
        engine.setTimer(_s * 20);
        async.elapse(_s);
        held.complete();
        async.flushMicrotasks();

        expect(engine.state.status, SoundscapeStatus.fadingOut);
        async.elapse(_s * 19);
        expect(engine.state.status, SoundscapeStatus.fadingOut);
        async.elapse(_s);
        expect(engine.state.status, SoundscapeStatus.stopped);
      });
    });

    test('counts from the next play when set while stopped', () {
      run((async) {
        engine.setTimer(_m * 30);
        async.flushMicrotasks();
        expect(engine.state.endsAt, isNull);
        async.elapse(_m * 10);

        play(async, [MixLayer(_fan, 1)]);

        expect(engine.state.endsAt, clock.now().add(_m * 30));
      });
    });
  });

  group('stop', () {
    test('fades out briefly, then releases everything', () {
      run((async) {
        engine.setTimer(_m * 30);
        play(async, [MixLayer(_rain, 0.5), MixLayer(_thunder, 1)]);
        engine.remove('thunder');

        Result<void>? result;
        engine.stop().then((r) => result = r);
        async.flushMicrotasks();
        expect(engine.state.status, SoundscapeStatus.fadingOut);
        expect(audio.buses[0].fades.last, (0.0, SoundscapeTiming.stopFade));

        async.elapse(SoundscapeTiming.stopFade);
        expect(result, isA<Ok<void>>());
        expect(engine.state.status, SoundscapeStatus.stopped);
        expect(engine.state.mix, [MixLayer(_rain, 0.5)]);
        expect(audio.openBuses, isEmpty);
        expect(audio.loaded, isEmpty);
        expect(audio.calls, ['activate', 'start', 'idle', 'deactivate']);

        async.elapse(const Duration(hours: 1));
        expect(audio.calls, hasLength(4));
      });
    });

    test('deactivates the session only once the output has stopped', () {
      run((async) {
        play(async, [MixLayer(_fan, 1)]);
        audio.idleHeld = Completer();

        Result<void>? result;
        engine.stop().then((r) => result = r);
        async.elapse(_s * 5);
        expect(audio.calls, ['activate', 'start', 'idle']);
        expect(result, isNull);

        audio.idleHeld!.complete();
        async.flushMicrotasks();
        expect(audio.calls, ['activate', 'start', 'idle', 'deactivate']);
        expect(result, isA<Ok<void>>());
      });
    });

    test('then play starts again at full volume with the same timer', () {
      run((async) {
        engine.setTimer(_m * 30);
        play(async, [MixLayer(_fan, 0.7)]);
        engine.stop();
        async.elapse(_s);

        play(async, engine.state.mix);

        expect(engine.state.status, SoundscapeStatus.playing);
        expect(audio.buses.last.fades, [(0.7, layerFade)]);
        expect(engine.state.endsAt, clock.now().add(_m * 30));
        expect(audio.calls.where((c) => c == 'activate'), hasLength(2));
      });
    });

    test('stops and reports a session that does not deactivate', () {
      run((async) {
        play(async, [MixLayer(_fan, 1)]);
        session.failDeactivate = StateError('busy');

        Result<void>? result;
        engine.stop().then((r) => result = r);
        async.elapse(_s);

        expect(result, isA<Err<void>>());
        expect(engine.state.status, SoundscapeStatus.stopped);
        expect(audio.openBuses, isEmpty);
        expect(audio.loaded, isEmpty);
      });
    });

    test('releases everything even when unloading or a bus fails', () {
      run((async) {
        play(async, [MixLayer(_rain, 1), MixLayer(_fan, 1)]);
        audio.failUnload.add('rain2');
        audio.failClose = true;

        Result<void>? result;
        engine.stop().then((r) => result = r);
        async.elapse(_s);

        expect(result, isA<Ok<void>>());
        expect(engine.state.status, SoundscapeStatus.stopped);
        expect(audio.buses.every((b) => b.closed), isTrue);
        expect(audio.loaded, isEmpty);
        expect(audio.calls.last, 'deactivate');
      });
    });

    test('does nothing when stopped', () {
      run((async) {
        expect(settle(async, engine.stop()), isA<Ok<void>>());
        expect(audio.calls, isEmpty);
        expect(states, isEmpty);
      });
    });
  });

  group('MixLayer', () {
    test('refuses a gap scale that is not finite and above zero', () {
      for (final scale in [0.0, -1.0, double.nan, double.infinity]) {
        expect(
          () => MixLayer(_thunder, 1, gapScale: scale),
          throwsArgumentError,
        );
      }
    });

    test('carries its gap scale through a volume and into equality', () {
      final layer = MixLayer(_thunder, 0.5, gapScale: 2);
      expect(layer.withVolume(0.3), MixLayer(_thunder, 0.3, gapScale: 2));
      expect(layer.withGapScale(3), MixLayer(_thunder, 0.5, gapScale: 3));
      expect(layer, isNot(MixLayer(_thunder, 0.5)));
      expect(MixLayer(_thunder, 0.5).gapScale, 1);
    });
  });

  test('dispose closes the states even when the session fails', () {
    fakeAsync((async) {
      final session = FakeSession()..failDeactivate = StateError('busy');
      final engine = SoundscapeEngine.withAudio(
        FakeAudio(session),
        session: session,
      );
      var done = false;
      engine.states.listen(null, onDone: () => done = true);
      engine.play([MixLayer(_fan, 1)]);
      async.flushMicrotasks();

      Object? error;
      engine.dispose().catchError((Object e) => error = e);
      async.flushMicrotasks();

      expect(error, isNull);
      expect(done, isTrue);
      expect(engine.state.status, SoundscapeStatus.stopped);
    });
  });
}
