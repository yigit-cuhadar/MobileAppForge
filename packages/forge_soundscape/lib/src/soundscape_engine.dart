import 'dart:async';
import 'dart:math';

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:forge_core/forge_core.dart';

import 'clip_cache.dart';
import 'layer_player.dart';
import 'schedule.dart';
import 'soloud_audio.dart';
import 'sound_layer.dart';
import 'soundscape_audio.dart';
import 'soundscape_session.dart';
import 'soundscape_state.dart';

/// Plays a mix of [SoundLayer]s and changes it live without a gap.
///
/// Calls run one after another in the order made. A layer added to a
/// playing mix fades in and a removed one fades out over two seconds; a
/// volume glides briefly. The sleep timer fades everything out over its
/// last [SoundscapeTiming.timerFade], then stops. Each layer has its own
/// bus and the engine fades those, never flutter_soloud's global volume,
/// so the app's other sounds are left alone.
class SoundscapeEngine {
  SoundscapeEngine({required SoundscapeSession session})
    : this.withAudio(SoloudAudio(), session: session);

  @visibleForTesting
  SoundscapeEngine.withAudio(
    this._audio, {
    required this._session,
    Random? random,
  }) : _random = random ?? Random(),
       _cache = ClipCache(_audio);

  final SoundscapeAudio _audio;
  final SoundscapeSession _session;
  final Random _random;
  final ClipCache _cache;

  final _states = StreamController<SoundscapeState>.broadcast();
  var _state = const SoundscapeState();
  final _players = <String, LayerPlayer>{};

  /// Removed layers fading out, closed when their fade ends.
  final _fading = <LayerPlayer>{};
  Future<void> _queue = Future.value();
  Timer? _endTimer;

  /// The master gain every layer's bus is scaled by: 1, or less while
  /// fading out.
  var _gain = 1.0;

  /// What [setLevel] scales every layer by.
  var _level = 1.0;

  /// Bumped whenever the timer's or a stop's fade is replaced, so a fade's
  /// queued end does not end a later one.
  var _generation = 0;

  SoundscapeState get state => _state;

  Stream<SoundscapeState> get states => _states.stream;

  /// Plays [mix]: starts it, or turns the playing mix into it. Layers kept
  /// keep their place in their takes; a layer whose definition changed
  /// starts again, and one whose volume or gap scale changed changes live.
  /// When a file does not load or a layer does not start, nothing changes.
  /// During the timer's fade, brings the volume back and counts the timer
  /// again from now.
  Future<Result<void>> play(List<MixLayer> mix) =>
      _run(() => guard(() => _play(mix, restartTimer: true)));

  /// Adds [layer] to the mix, or replaces the one with its id; heard at
  /// once when playing. Like [remove], [setVolume] and [setGapScale], it
  /// leaves the timer's fade going: only [play] and [setTimer] stop it.
  Future<Result<void>> add(MixLayer layer) => _run(
    () => guard(() async {
      final mix = [
        for (final l in _state.mix)
          if (l.id != layer.id) l,
        layer,
      ];
      if (_state.isPlaying) return _play(mix, restartTimer: false);
      _emit(mix: mix);
    }),
  );

  /// Removes the layer [id] from the mix.
  Future<Result<void>> remove(String id) => _run(
    () => guard(() async {
      final mix = [
        for (final l in _state.mix)
          if (l.id != id) l,
      ];
      if (_players.remove(id) case final player?) _retire(player);
      _emit(mix: mix);
    }),
  );

  /// Sets the volume, 0 to 1, of the layer [id] in the mix.
  Future<Result<void>> setVolume(String id, double volume) => _run(
    () => guard(() async {
      final mix = [
        for (final l in _state.mix) l.id == id ? l.withVolume(volume) : l,
      ];
      _players[id]?.setVolume(volume, volumeGlide);
      _emit(mix: mix);
    }),
  );

  /// Sets how far apart, as a multiple of its gaps, the shots of the
  /// scatter layer [id] play; see [MixLayer.gapScale]. A shot already
  /// waiting keeps its turn and its wait left is scaled with it, though
  /// never to end within the scaled shortest gap of the last shot. Like
  /// [setVolume], it leaves the timer alone.
  Future<Result<void>> setGapScale(String id, double scale) => _run(
    () => guard(() async {
      final mix = [
        for (final l in _state.mix) l.id == id ? l.withGapScale(scale) : l,
      ];
      _players[id]?.setGapScale(scale);
      _emit(mix: mix);
    }),
  );

  /// Makes every layer [level] times as loud as mixed, for a session that
  /// plays quieter than the one the mix was balanced in (iOS's
  /// play-and-record beside a recording); 1 is as mixed. It glides
  /// briefly, holds through [play] and [stop] until set again and leaves
  /// the timer alone.
  Future<Result<void>> setLevel(double level) => _run(
    () => guard(() async {
      if (level <= 0) throw ValidationFailure('Level $level');
      _level = level;
      _fadeMaster(_gain, volumeGlide);
    }),
  );

  /// Stops playback [duration] from now, or from the next [play] when
  /// stopped; null plays on until [stop]. A new timer during the timer's
  /// fade brings the volume back.
  Future<Result<void>> setTimer(Duration? duration) => _run(
    () => guard(() async {
      if (duration != null && duration.isNegative) {
        throw ValidationFailure('Timer $duration');
      }
      _emit(timer: () => duration);
      if (!_state.isPlaying) return;
      if (_state.status == SoundscapeStatus.fadingOut) {
        _fadeMaster(1, layerFade);
      }
      _startTimer();
    }),
  );

  /// Fades out over [SoundscapeTiming.stopFade] and stops. The mix and the
  /// timer stay for the next [play]. Stopped even when it fails.
  Future<Result<void>> stop() => _run(
    () => guard(() async {
      if (!_state.isPlaying) return;
      _endTimer?.cancel();
      _generation++;
      _emit(status: SoundscapeStatus.fadingOut);
      _fadeMaster(0, SoundscapeTiming.stopFade);
      await Future<void>.delayed(SoundscapeTiming.stopFade);
      await _teardown();
    }),
  );

  /// Stops at once and closes [states]. Never throws.
  Future<void> dispose() => _run(() async {
    try {
      if (_state.isPlaying) await _teardown();
    } catch (e, s) {
      Log.e('forge_soundscape', 'Dispose', e, s);
    } finally {
      await _states.close();
    }
  });

  Future<T> _run<T>(Future<T> Function() op) {
    final result = _queue.then((_) => op());
    _queue = result.then((_) {}, onError: (Object _) {});
    return result;
  }

  Future<void> _play(List<MixLayer> mix, {required bool restartTimer}) async {
    final ids = mix.map((l) => l.id).toSet();
    if (ids.length != mix.length) {
      throw ValidationFailure('Layer ids repeat in $ids');
    }
    final starting = !_state.isPlaying;
    final added = [
      for (final l in mix)
        if (_players[l.id]?.layer != l.layer) l,
    ];
    if (starting) await _session.activate();
    final List<LayerPlayer> players;
    try {
      if (starting) {
        await _audio.start();
        _gain = 1;
      }
      players = await settleAll([
        for (final l in added)
          LayerPlayer.load(l.layer, _audio, _cache, _random),
      ], (_, p) => p.close());
      await _startAll(added, players);
    } catch (_) {
      if (starting) {
        try {
          await _release();
        } catch (e, s) {
          Log.e('forge_soundscape', 'Releasing after a failed start', e, s);
        }
      }
      rethrow;
    }

    for (final id in _players.keys.toList()) {
      final layer = mix.where((l) => l.id == id).firstOrNull;
      if (layer == null || _players[id]!.layer != layer.layer) {
        _retire(_players.remove(id)!);
      } else {
        _players[id]!
          ..setVolume(layer.volume, volumeGlide)
          ..setGapScale(layer.gapScale);
      }
    }
    for (final (i, layer) in added.indexed) {
      _players[layer.id] = players[i];
    }

    final fading = _state.status == SoundscapeStatus.fadingOut;
    _emit(mix: mix, status: starting ? SoundscapeStatus.playing : null);
    if (fading && restartTimer) _fadeMaster(1, layerFade);
    if (starting || (fading && restartTimer)) _startTimer();
  }

  /// Starts [players], or on a failure closes them all and throws.
  Future<void> _startAll(List<MixLayer> mix, List<LayerPlayer> players) async {
    try {
      for (final (i, layer) in mix.indexed) {
        players[i]
          ..setGapScale(layer.gapScale)
          ..start(layer.volume, _gain * _level, layerFade);
      }
    } catch (_) {
      for (final p in players) {
        await p.close();
      }
      rethrow;
    }
  }

  /// Counts the timer from now and schedules its fade.
  void _startTimer() {
    _endTimer?.cancel();
    final generation = ++_generation;
    final timer = _state.timer;
    final endsAt = timer == null ? null : clock.now().add(timer);
    _emit(status: SoundscapeStatus.playing, endsAt: () => endsAt);
    if (timer == null) return;
    final fade = timer < SoundscapeTiming.timerFade
        ? timer
        : SoundscapeTiming.timerFade;

    void fadeOutNow() {
      _emit(status: SoundscapeStatus.fadingOut);
      _fadeStep(fadeOut(1, fade), 0, generation);
    }

    if (timer > fade) {
      _endTimer = Timer(timer - fade, fadeOutNow);
    } else {
      fadeOutNow();
    }
  }

  void _fadeStep(List<FadeStep> steps, int i, int generation) {
    if (i == steps.length) {
      unawaited(
        _run(() async {
          if (generation != _generation) return;
          await guard(_teardown);
        }),
      );
      return;
    }
    _fadeMaster(steps[i].gain, steps[i].length);
    _endTimer = Timer(
      steps[i].length,
      () => _fadeStep(steps, i + 1, generation),
    );
  }

  void _fadeMaster(double to, Duration time) {
    _gain = to;
    for (final player in _players.values) {
      try {
        player.setGain(to * _level, time);
      } catch (e, s) {
        Log.e('forge_soundscape', 'Fading ${player.layer.id}', e, s);
      }
    }
  }

  void _retire(LayerPlayer player) {
    try {
      player.fadeOut(layerFade);
    } catch (e, s) {
      Log.e('forge_soundscape', 'Fading out ${player.layer.id}', e, s);
      unawaited(player.close());
      return;
    }
    _fading.add(player);
    Timer(layerFade, () {
      if (_fading.remove(player)) unawaited(player.close());
    });
  }

  /// Closes every layer and releases the audio and the session; stopped
  /// whatever fails.
  Future<void> _teardown() async {
    _endTimer?.cancel();
    _generation++;
    final players = [..._players.values, ..._fading];
    _players.clear();
    _fading.clear();
    try {
      for (final player in players) {
        await player.close();
      }
      await _release();
    } finally {
      _emit(status: SoundscapeStatus.stopped, endsAt: () => null);
    }
  }

  /// Lets the audio idle and, once its output has stopped, deactivates the
  /// session, which may throw.
  Future<void> _release() async {
    try {
      await _audio.idle();
    } catch (e, s) {
      Log.e('forge_soundscape', 'Idling the audio', e, s);
    }
    await _session.deactivate();
  }

  void _emit({
    SoundscapeStatus? status,
    List<MixLayer>? mix,
    Duration? Function()? timer,
    DateTime? Function()? endsAt,
  }) {
    final next = SoundscapeState(
      status: status ?? _state.status,
      mix: mix ?? _state.mix,
      timer: timer == null ? _state.timer : timer(),
      endsAt: endsAt == null ? _state.endsAt : endsAt(),
    );
    if (next == _state) return;
    _state = next;
    if (!_states.isClosed) _states.add(next);
  }
}
