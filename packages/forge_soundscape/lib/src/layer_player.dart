import 'dart:async';
import 'dart:math';

import 'package:clock/clock.dart';
import 'package:forge_core/forge_core.dart';

import 'clip_cache.dart';
import 'schedule.dart';
import 'sound_layer.dart';
import 'soundscape_audio.dart';

/// How long a layer waits to try again after the audio engine refused one
/// of its turns.
const retryAfter = Duration(seconds: 5);

/// Plays one layer through its own bus. The bus's volume is the layer's
/// volume times the engine's master gain.
sealed class LayerPlayer {
  LayerPlayer(this.layer, this._audio, this._cache, this._clips);

  /// Acquires every file of [layer]; if one fails, releases the rest. Loop
  /// takes stream from disk: a mix's takes decoded whole would take
  /// hundreds of MB. One-shots are short and load into memory.
  static Future<LayerPlayer> load(
    SoundLayer layer,
    SoundscapeAudio audio,
    ClipCache cache,
    Random random,
  ) async {
    final clips = await settleAll([
      for (final a in _paths(layer))
        cache.acquire(a, streamed: layer is LoopLayer),
    ], (i, _) => cache.release(_paths(layer)[i]));
    return switch (layer) {
      LoopLayer() => _LoopPlayer(layer, audio, cache, clips, random),
      ScatterLayer() => _ScatterPlayer(layer, audio, cache, clips, random),
    };
  }

  static List<String> _paths(SoundLayer layer) => switch (layer) {
    LoopLayer(:final takes) => takes,
    ScatterLayer(:final shots) => shots,
  };

  final SoundLayer layer;
  final SoundscapeAudio _audio;
  final ClipCache _cache;
  final List<AudioClip> _clips;
  AudioBus? _bus;
  Timer? _timer;
  var _volume = 0.0;
  var _gain = 0.0;

  AudioBus get _started => _bus!;

  /// Opens the bus silent and fades it in over [fade].
  void start(double volume, double gain, Duration fade) {
    _volume = volume;
    _gain = gain;
    _bus = _audio.openBus(0)..fadeVolume(volume * gain, fade);
    _begin();
  }

  void _begin();

  /// Picks up after the audio engine refused a turn.
  void _resume();

  void setVolume(double volume, Duration time) {
    _volume = volume;
    _started.fadeVolume(_volume * _gain, time);
  }

  /// Multiplies a scatter layer's gaps by [scale]; nothing for a loop.
  void setGapScale(double scale) {}

  void setGain(double gain, Duration time) {
    _gain = gain;
    _started.fadeVolume(_volume * _gain, time);
  }

  /// Fades to silence and stops scheduling; the caller closes the player.
  void fadeOut(Duration fade) {
    _timer?.cancel();
    _started.fadeVolume(0, fade);
  }

  /// Stops the bus and releases the files. Never throws: a failure is
  /// logged, and the rest is still released.
  Future<void> close() async {
    _timer?.cancel();
    try {
      _bus?.close();
    } catch (e, s) {
      Log.e('forge_soundscape', 'Closing ${layer.id}', e, s);
    }
    for (final path in _paths(layer)) {
      try {
        await _cache.release(path);
      } catch (e, s) {
        Log.e('forge_soundscape', 'Releasing $path', e, s);
      }
    }
  }

  /// Runs [turn] after [delay]; if the audio engine throws, logs it and
  /// carries on with [_resume].
  void _after(Duration delay, void Function() turn) {
    _timer = Timer(delay, () {
      try {
        turn();
      } catch (e, s) {
        Log.e('forge_soundscape', 'Turn of ${layer.id}', e, s);
        _resume();
      }
    });
  }
}

final class _LoopPlayer extends LayerPlayer {
  _LoopPlayer(super.layer, super.audio, super.cache, super.clips, Random random)
    : _planner = LoopPlanner([for (final c in clips) c.length], random);

  final LoopPlanner _planner;
  late AudioVoice _voice;

  @override
  void _begin() {
    final turn = _planner.next();
    _voice = _started.play(
      _clips[turn.take],
      looping: true,
      startAt: turn.startAt,
    );
    if (_clips.length > 1) _after(turn.hold + _planner.crossfade, _crossfade);
  }

  @override
  void _resume() => _after(retryAfter, _crossfade);

  void _crossfade() {
    final turn = _planner.next();
    final incoming = _started.play(
      _clips[turn.take],
      volume: 0,
      looping: true,
      startAt: turn.startAt,
    );
    final outgoing = _voice..stopAfter(_planner.crossfade);
    _voice = incoming;
    _step(crossfade(_planner.crossfade), 0, incoming, outgoing, turn.hold);
  }

  void _step(
    List<CrossfadeStep> steps,
    int i,
    AudioVoice incoming,
    AudioVoice outgoing,
    Duration hold,
  ) {
    if (i == steps.length) return _after(hold, _crossfade);
    final step = steps[i];
    incoming.fadeVolume(step.fadeIn, step.length);
    outgoing.fadeVolume(step.fadeOut, step.length);
    _after(step.length, () => _step(steps, i + 1, incoming, outgoing, hold));
  }
}

final class _ScatterPlayer extends LayerPlayer {
  _ScatterPlayer(
    ScatterLayer super.layer,
    super.audio,
    super.cache,
    super.clips,
    Random random,
  ) : _planner = ScatterPlanner(
        clips.length,
        layer.minGap,
        layer.maxGap,
        random,
      );

  final ScatterPlanner _planner;

  /// The shot waiting to play, due at [_due].
  ShotTurn? _turn;
  var _due = DateTime(0);
  DateTime? _lastShot;

  @override
  void _begin() {
    final turn = _planner.next();
    _wait(turn, turn.delay);
  }

  void _wait(ShotTurn turn, Duration delay) {
    _turn = turn;
    _due = clock.now().add(delay);
    _after(delay, () {
      _lastShot = clock.now();
      _begin();
      _started.play(_clips[turn.shot], volume: turn.volume, pan: turn.pan);
    });
  }

  @override
  void setGapScale(double scale) {
    final turn = _turn;
    if (turn == null || scale == _planner.scale) {
      _planner.scale = scale;
      return;
    }
    final now = clock.now();
    _timer?.cancel();
    _wait(
      turn,
      _planner.rescale(scale, _due.difference(now), switch (_lastShot) {
        final last? => now.difference(last),
        null => null,
      }),
    );
  }

  // The next shot is scheduled before this one plays.
  @override
  void _resume() {}
}

/// Waits for all [futures]; if one fails, undoes the others and throws the
/// first failure. An undo that fails is logged.
Future<List<T>> settleAll<T extends Object>(
  List<Future<T>> futures,
  Future<void> Function(int index, T value) undo,
) async {
  (Object, StackTrace)? failure;
  final values = await Future.wait([
    for (final f in futures)
      f.then<T?>(
        (v) => v,
        onError: (Object e, StackTrace s) {
          failure ??= (e, s);
          return null;
        },
      ),
  ]);
  if (failure case (final error, final stack)) {
    for (final (i, v) in values.indexed) {
      if (v == null) continue;
      try {
        await undo(i, v);
      } catch (e, s) {
        Log.e('forge_soundscape', 'Undoing a load', e, s);
      }
    }
    Error.throwWithStackTrace(error, stack);
  }
  return values.cast<T>();
}
