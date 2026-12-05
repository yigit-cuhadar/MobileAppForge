import 'dart:async';
import 'dart:math';

import 'schedule.dart';
import 'sound_layer.dart';
import 'soundscape_audio.dart';

/// Plays one layer through its own bus, whose volume is the layer's.
sealed class LayerPlayer {
  LayerPlayer(this.layer, this._audio, this._clips);

  /// Loads every file of [layer]; if one fails, unloads the rest.
  static Future<LayerPlayer> load(
    SoundLayer layer,
    SoundscapeAudio audio,
    Random random,
  ) async {
    final assets = switch (layer) {
      LoopLayer(:final takes) => takes,
      ScatterLayer(:final shots) => shots,
    };
    final clips = await loadAll([
      for (final a in assets) audio.load(a),
    ], audio.unload);
    return switch (layer) {
      LoopLayer() => _LoopPlayer(layer, audio, clips, random),
      ScatterLayer() => _ScatterPlayer(layer, audio, clips, random),
    };
  }

  final SoundLayer layer;
  final SoundscapeAudio _audio;
  final List<AudioClip> _clips;
  late final AudioBus _bus;
  Timer? _timer;

  /// Opens the bus silent and fades it to [volume] over [fade].
  void start(double volume, Duration fade) {
    _bus = _audio.openBus(0)..fadeVolume(volume, fade);
    _begin();
  }

  void _begin();

  void setVolume(double volume, Duration glide) =>
      _bus.fadeVolume(volume, glide);

  /// Fades to silence; the caller closes the player after [fade].
  void fadeOut(Duration fade) {
    _timer?.cancel();
    _bus.fadeVolume(0, fade);
  }

  Future<void> close() async {
    _timer?.cancel();
    _bus.close();
    await unload();
  }

  /// Unloads the files of a player never started.
  Future<void> unload() =>
      Future.wait([for (final c in _clips) _audio.unload(c)]);
}

final class _LoopPlayer extends LayerPlayer {
  _LoopPlayer(super.layer, super.audio, super.clips, Random random)
    : _planner = LoopPlanner([for (final c in clips) c.length], random);

  final LoopPlanner _planner;
  late AudioVoice _voice;

  @override
  void _begin() {
    final turn = _planner.next();
    _voice = _bus.play(_clips[turn.take], looping: true, startAt: turn.startAt);
    if (_clips.length > 1) _schedule(turn.hold + _planner.crossfade);
  }

  void _schedule(Duration after) => _timer = Timer(after, _crossfade);

  void _crossfade() {
    final turn = _planner.next();
    final fade = _planner.crossfade;
    final next = _bus.play(
      _clips[turn.take],
      volume: 0,
      looping: true,
      startAt: turn.startAt,
    )..fadeVolume(1, fade);
    _voice
      ..fadeVolume(0, fade)
      ..stopAfter(fade);
    _voice = next;
    _schedule(fade + turn.hold);
  }
}

final class _ScatterPlayer extends LayerPlayer {
  _ScatterPlayer(
    ScatterLayer super.layer,
    super.audio,
    super.clips,
    Random random,
  ) : _planner = ScatterPlanner(
        clips.length,
        layer.minGap,
        layer.maxGap,
        random,
      );

  final ScatterPlanner _planner;

  @override
  void _begin() {
    final turn = _planner.next();
    _timer = Timer(turn.delay, () {
      _bus.play(_clips[turn.shot], volume: turn.volume, pan: turn.pan);
      _begin();
    });
  }
}

/// Waits for every one of [loads]; if one fails, undoes the others and
/// throws the first failure.
Future<List<T>> loadAll<T extends Object>(
  List<Future<T>> loads,
  Future<void> Function(T) undo,
) async {
  final results = await Future.wait([
    for (final l in loads) l.then<T?>((v) => v, onError: (Object _) => null),
  ]);
  if (results.contains(null)) {
    await Future.wait([for (final v in results.nonNulls) undo(v)]);
    await Future.wait(loads);
  }
  return results.cast<T>();
}
