import 'dart:math';

import 'package:clock/clock.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forge_core/forge_core.dart';
import 'package:forge_soundscape/forge_soundscape.dart';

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

  Result<void>? play(FakeAsync async, List<MixLayer> mix) {
    Result<void>? result;
    engine.play(mix).then((r) => result = r);
    async.flushMicrotasks();
    return result;
  }

  group('play', () {
    test('activates the session, starts the audio and fades layers in', () {
      run((async) {
        final result = play(async, [MixLayer(_rain, 0.6), MixLayer(_fan, 0.3)]);

        expect(result, isA<Ok<void>>());
        expect(audio.calls, ['activate', 'start']);
        expect(audio.loaded, ['rain1', 'rain2', 'rain3', 'fan1']);
        expect(audio.masterVolume, 1);
        expect(audio.buses, hasLength(2));
        expect(audio.buses[0].fades, [(0.6, SoundscapeTiming.layerFade)]);
        expect(audio.buses[1].fades, [(0.3, SoundscapeTiming.layerFade)]);
        final take = audio.buses[0].voices.single;
        expect(take.looping, isTrue);
        expect(take.volume, 1);
        expect(engine.state.status, SoundscapeStatus.playing);
        expect(engine.state.mix, [MixLayer(_rain, 0.6), MixLayer(_fan, 0.3)]);
        expect(engine.state.endsAt, isNull);
        expect(states.last, engine.state);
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
        expect(rain.fades.last, (0.8, SoundscapeTiming.volumeGlide));
        expect(rain.closed, isFalse);
        expect(fan.fades.last, (0.0, SoundscapeTiming.layerFade));
        expect(audio.buses[2].fades, [(0.5, SoundscapeTiming.layerFade)]);
        expect(fan.closed, isFalse);
        expect(audio.loaded, contains('fan1'));

        async.elapse(SoundscapeTiming.layerFade);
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
        expect(audio.buses.last.voices.single.asset, 'fan2');
      });
    });

    test('changes nothing when a file does not load', () {
      run((async) {
        play(async, [MixLayer(_fan, 0.3)]);
        audio.failing.add('rain2');

        final result = play(async, [MixLayer(_fan, 0.5), MixLayer(_rain, 1)]);

        expect(result, isA<Err<void>>());
        expect(audio.loaded, ['fan1']);
        expect(audio.buses, hasLength(1));
        expect(audio.buses.single.fades, hasLength(1));
        expect(engine.state.mix, [MixLayer(_fan, 0.3)]);
        expect(engine.state.status, SoundscapeStatus.playing);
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

  group('a loop layer', () {
    test('crossfades to another take at a random point', () {
      run((async) {
        play(async, [MixLayer(_rain, 1)]);
        final bus = audio.buses.single;

        async.elapse(_m * 10);

        final voices = bus.voices;
        expect(voices.length, greaterThan(20));
        for (var i = 1; i < voices.length; i++) {
          final before = voices[i - 1];
          final next = voices[i];
          expect(next.asset, isNot(before.asset));
          expect(next.looping, isTrue);
          expect(next.fades.first, (1.0, SoundscapeTiming.maxCrossfade));
          expect(before.fades.last, (0.0, SoundscapeTiming.maxCrossfade));
          expect(before.stoppedAfter, SoundscapeTiming.maxCrossfade);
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
          expect(shots[i].asset, isNot(shots[i - 1].asset));
          final gap = shots[i].at.difference(shots[i - 1].at);
          expect(gap, greaterThanOrEqualTo(_s * 20));
          expect(gap, lessThanOrEqualTo(_s * 90));
        }
        expect(shots.every((s) => !s.looping), isTrue);
        expect(shots.map((s) => s.volume).toSet().length, greaterThan(1));
        expect(shots.map((s) => s.pan).toSet().length, greaterThan(1));
      });
    });

    test('stops scheduling when removed', () {
      run((async) {
        play(async, [MixLayer(_thunder, 1)]);
        engine.remove('thunder');
        async.flushMicrotasks();
        final count = audio.buses.single.voices.length;

        async.elapse(_m * 10);

        expect(audio.buses.single.voices, hasLength(count));
        expect(audio.buses.single.closed, isTrue);
      });
    });
  });

  group('editing the mix', () {
    test('while playing is heard at once', () {
      run((async) {
        play(async, [MixLayer(_rain, 0.5)]);

        engine.setVolume('rain', 0.2);
        engine.add(MixLayer(_fan, 0.4));
        engine.remove('rain');
        async.flushMicrotasks();

        final rain = audio.buses[0];
        expect(rain.fades[1], (0.2, SoundscapeTiming.volumeGlide));
        expect(rain.fades.last, (0.0, SoundscapeTiming.layerFade));
        expect(audio.buses[1].fades, [(0.4, SoundscapeTiming.layerFade)]);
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
  });

  group('the timer', () {
    test('fades out over its last 30 seconds, then stops', () {
      run((async) {
        engine.setTimer(_m * 15);
        play(async, [MixLayer(_rain, 1), MixLayer(_thunder, 1)]);
        final start = clock.now();
        expect(engine.state.endsAt, start.add(_m * 15));

        async.elapse(_m * 15 - _s * 31);
        expect(engine.state.status, SoundscapeStatus.playing);
        expect(audio.master, [(1.0, Duration.zero)]);

        async.elapse(_s);
        expect(engine.state.status, SoundscapeStatus.fadingOut);
        async.elapse(_s * 29);
        expect(audio.master.skip(1), [
          for (final step in fadeOutSteps) (step, _s * 5),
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
        expect(audio.master[1].$2, _s * 2);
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

    test('set again during its fade brings the volume back', () {
      run((async) {
        engine.setTimer(_m);
        play(async, [MixLayer(_fan, 1)]);
        async.elapse(_s * 45);
        expect(engine.state.status, SoundscapeStatus.fadingOut);

        engine.setTimer(_m * 30);
        async.flushMicrotasks();

        expect(engine.state.status, SoundscapeStatus.playing);
        expect(audio.master.last, (1.0, SoundscapeTiming.layerFade));
        async.elapse(_m * 29);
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
        expect(audio.master.last, (1.0, SoundscapeTiming.layerFade));
        expect(engine.state.endsAt, clock.now().add(_m));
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
        play(async, [MixLayer(_rain, 1), MixLayer(_thunder, 1)]);
        engine.remove('thunder');

        engine.stop();
        async.flushMicrotasks();
        expect(engine.state.status, SoundscapeStatus.fadingOut);
        expect(audio.master.last, (0.0, SoundscapeTiming.stopFade));

        async.elapse(SoundscapeTiming.stopFade);
        expect(engine.state.status, SoundscapeStatus.stopped);
        expect(engine.state.mix, [MixLayer(_rain, 1)]);
        expect(audio.openBuses, isEmpty);
        expect(audio.loaded, isEmpty);
        expect(audio.calls, ['activate', 'start', 'idle', 'deactivate']);

        async.elapse(const Duration(hours: 1));
        expect(audio.calls, hasLength(4));
      });
    });

    test('then play starts again with the same timer', () {
      run((async) {
        engine.setTimer(_m * 30);
        play(async, [MixLayer(_fan, 1)]);
        engine.stop();
        async.elapse(_s);

        play(async, engine.state.mix);

        expect(engine.state.status, SoundscapeStatus.playing);
        expect(audio.master.last, (1.0, Duration.zero));
        expect(engine.state.endsAt, clock.now().add(_m * 30));
        expect(audio.calls.where((c) => c == 'activate'), hasLength(2));
      });
    });

    test('does nothing when stopped', () {
      run((async) {
        engine.stop();
        async.flushMicrotasks();
        expect(audio.calls, isEmpty);
        expect(states, isEmpty);
      });
    });
  });
}

/// The gains of a fade from 1 over six steps.
final fadeOutSteps = [for (var k = 1; k <= 6; k++) pow(1 - k / 6, 2)];
