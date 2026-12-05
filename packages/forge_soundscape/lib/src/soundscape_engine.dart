import 'dart:async';
import 'dart:math';

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:forge_core/forge_core.dart';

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
/// playing mix fades in and a removed one fades out over
/// [SoundscapeTiming.layerFade]; a volume glides over
/// [SoundscapeTiming.volumeGlide]. The sleep timer fades everything out
/// over its last [SoundscapeTiming.timerFade], then stops.
class SoundscapeEngine {
  SoundscapeEngine({required SoundscapeSession session})
    : this.withAudio(SoloudAudio(), session: session);

  @visibleForTesting
  SoundscapeEngine.withAudio(
    this._audio, {
    required this._session,
    Random? random,
  }) : _random = random ?? Random();

  final SoundscapeAudio _audio;
  final SoundscapeSession _session;
  final Random _random;

  final _states = StreamController<SoundscapeState>.broadcast();
  var _state = const SoundscapeState();
  final _players = <String, LayerPlayer>{};

  /// Removed layers fading out, closed when their fade ends.
  final _fading = <LayerPlayer>{};
  Future<void> _queue = Future.value();
  Timer? _endTimer;

  SoundscapeState get state => _state;

  Stream<SoundscapeState> get states => _states.stream;

  /// Plays [mix]: starts it, or turns the playing mix into it. Layers kept
  /// keep their place in their takes; a layer whose definition changed
  /// starts again. When a file does not load, nothing changes.
  Future<Result<void>> play(List<MixLayer> mix) =>
      _run(() => guard(() => _play(mix)));

  /// Adds [layer] to the mix, or replaces the one with its id; heard at
  /// once when playing.
  Future<Result<void>> add(MixLayer layer) => _run(
    () => guard(() async {
      final mix = [
        for (final l in _state.mix)
          if (l.id != layer.id) l,
        layer,
      ];
      if (_state.isPlaying) return _play(mix);
      _emit(mix: mix);
    }),
  );

  /// Removes the layer [id] from the mix.
  Future<void> remove(String id) => _run(() async {
    final mix = [
      for (final l in _state.mix)
        if (l.id != id) l,
    ];
    if (_players.remove(id) case final player?) _retire(player);
    _emit(mix: mix);
  });

  /// Sets the volume, 0 to 1, of the layer [id] in the mix.
  Future<void> setVolume(String id, double volume) => _run(() async {
    final mix = [
      for (final l in _state.mix) l.id == id ? l.withVolume(volume) : l,
    ];
    _players[id]?.setVolume(volume, SoundscapeTiming.volumeGlide);
    _emit(mix: mix);
  });

  /// Stops playback [duration] from now, or from the next [play] when
  /// stopped; null plays on until [stop]. A new timer during the timer's
  /// fade brings the volume back.
  Future<void> setTimer(Duration? duration) => _run(() async {
    _emit(timer: () => duration);
    if (!_state.isPlaying) return;
    if (_state.status == SoundscapeStatus.fadingOut) {
      _audio.fadeMaster(1, SoundscapeTiming.layerFade);
    }
    _startTimer();
  });

  /// Fades out over [SoundscapeTiming.stopFade] and stops. The mix and the
  /// timer stay for the next [play].
  Future<void> stop() => _run(() async {
    if (!_state.isPlaying) return;
    _endTimer?.cancel();
    _emit(status: SoundscapeStatus.fadingOut);
    _audio.fadeMaster(0, SoundscapeTiming.stopFade);
    await Future<void>.delayed(SoundscapeTiming.stopFade);
    await _teardown();
  });

  /// Stops at once and closes [states].
  Future<void> dispose() => _run(() async {
    if (_state.isPlaying) await _teardown();
    await _states.close();
  });

  Future<T> _run<T>(Future<T> Function() op) {
    final result = _queue.then((_) => op());
    _queue = result.then((_) {}, onError: (Object _) {});
    return result;
  }

  Future<void> _play(List<MixLayer> mix) async {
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
      if (starting) await _audio.start();
      players = await loadAll([
        for (final l in added) LayerPlayer.load(l.layer, _audio, _random),
      ], (p) => p.unload());
    } catch (_) {
      if (starting) await _release();
      rethrow;
    }

    for (final id in _players.keys.toList()) {
      final layer = mix.where((l) => l.id == id).firstOrNull;
      if (layer == null || _players[id]!.layer != layer.layer) {
        _retire(_players.remove(id)!);
      } else {
        _players[id]!.setVolume(layer.volume, SoundscapeTiming.volumeGlide);
      }
    }
    for (final (i, layer) in added.indexed) {
      _players[layer.id] = players[i]
        ..start(layer.volume, SoundscapeTiming.layerFade);
    }

    if (starting) {
      _audio.fadeMaster(1, Duration.zero);
    } else if (_state.status == SoundscapeStatus.fadingOut) {
      _audio.fadeMaster(1, SoundscapeTiming.layerFade);
    }
    final restart = starting || _state.status == SoundscapeStatus.fadingOut;
    _emit(mix: mix, status: SoundscapeStatus.playing);
    if (restart) _startTimer();
  }

  /// Counts the timer from now and schedules its fade.
  void _startTimer() {
    _endTimer?.cancel();
    final timer = _state.timer;
    final endsAt = timer == null ? null : clock.now().add(timer);
    _emit(status: SoundscapeStatus.playing, endsAt: () => endsAt);
    if (timer == null) return;
    final fade = timer < SoundscapeTiming.timerFade
        ? timer
        : SoundscapeTiming.timerFade;
    void fadeOutNow() {
      _emit(status: SoundscapeStatus.fadingOut);
      _fadeStep(fadeOut(1, fade), 0);
    }

    if (timer > fade) {
      _endTimer = Timer(timer - fade, fadeOutNow);
    } else {
      fadeOutNow();
    }
  }

  void _fadeStep(List<FadeStep> steps, int i) {
    if (i == steps.length) {
      unawaited(
        _run(() async {
          if (_state.status == SoundscapeStatus.fadingOut) await _teardown();
        }),
      );
      return;
    }
    _audio.fadeMaster(steps[i].gain, steps[i].length);
    _endTimer = Timer(steps[i].length, () => _fadeStep(steps, i + 1));
  }

  void _retire(LayerPlayer player) {
    player.fadeOut(SoundscapeTiming.layerFade);
    _fading.add(player);
    Timer(SoundscapeTiming.layerFade, () {
      if (_fading.remove(player)) unawaited(player.close());
    });
  }

  Future<void> _teardown() async {
    _endTimer?.cancel();
    final players = [..._players.values, ..._fading];
    _players.clear();
    _fading.clear();
    await Future.wait([for (final p in players) p.close()]);
    await _release();
    _emit(status: SoundscapeStatus.stopped, endsAt: () => null);
  }

  Future<void> _release() async {
    _audio.idle();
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
