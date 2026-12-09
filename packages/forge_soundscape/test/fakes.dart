import 'dart:async';

import 'package:clock/clock.dart';
import 'package:forge_core/forge_core.dart';
import 'package:forge_soundscape/forge_soundscape.dart';
import 'package:forge_soundscape/src/soundscape_audio.dart';

class FakeSession implements SoundscapeSession {
  final calls = <String>[];
  Object? failActivate;
  Object? failDeactivate;

  @override
  Future<void> activate() async {
    calls.add('activate');
    if (failActivate case final error?) throw error;
  }

  @override
  Future<void> deactivate() async {
    calls.add('deactivate');
    if (failDeactivate case final error?) throw error;
  }
}

/// A second load of a loaded file gives the same clip, and unloading a clip
/// that is not loaded is an error: a file loaded twice shows.
class FakeAudio implements SoundscapeAudio {
  FakeAudio(this.session);

  final FakeSession session;

  /// Loading these throws a `NotFoundFailure`, as a file that cannot be
  /// opened does.
  final failing = <String>{};

  /// Loading these throws an error that is no `Failure`, as a corrupt file
  /// does.
  final corrupt = <String>{};
  final failUnload = <String>{};

  /// Loads of these paths wait until completed.
  final held = <String, Completer<void>>{};
  final loads = <String>[];

  /// The paths loaded streamed.
  final streamed = <String>{};
  final _clips = <String, FakeClip>{};
  final buses = <FakeBus>[];
  var running = false;

  /// Opening a bus throws once this many more have opened.
  int? openBusFailsAfter;

  /// Every bus closing throws.
  var failClose = false;

  /// Every bus's play throws.
  var failPlay = false;

  /// The session's calls and this audio's, in order.
  List<String> get calls => session.calls;

  List<String> get loaded => _clips.keys.toList();

  List<FakeBus> get openBuses => [
    for (final b in buses)
      if (!b.closed) b,
  ];

  @override
  Future<void> start() async {
    calls.add('start');
    running = true;
  }

  /// [idle] waits until completed.
  Completer<void>? idleHeld;

  @override
  Future<void> idle() async {
    calls.add('idle');
    await idleHeld?.future;
    running = false;
  }

  @override
  Future<AudioClip> load(String path, {required bool streamed}) async {
    loads.add(path);
    if (streamed) this.streamed.add(path);
    await held[path]?.future;
    if (failing.contains(path)) throw NotFoundFailure('No $path');
    if (corrupt.contains(path)) throw StateError('Corrupt $path');
    return _clips[path] ??= FakeClip(path, const Duration(seconds: 30));
  }

  @override
  Future<void> unload(AudioClip clip) async {
    final path = (clip as FakeClip).path;
    if (!identical(_clips.remove(path), clip)) {
      throw StateError('$path unloaded twice');
    }
    if (failUnload.contains(path)) throw StateError('Unloading $path');
  }

  @override
  AudioBus openBus(double volume) {
    if (openBusFailsAfter case final n?) {
      if (n == 0) throw StateError('No bus');
      openBusFailsAfter = n - 1;
    }
    final bus = FakeBus(this, volume);
    buses.add(bus);
    return bus;
  }
}

class FakeClip implements AudioClip {
  FakeClip(this.path, this.length);

  final String path;

  @override
  final Duration length;
}

class FakeBus implements AudioBus {
  FakeBus(this._audio, this.volume);

  final FakeAudio _audio;
  double volume;
  final fades = <(double, Duration)>[];
  final voices = <FakeVoice>[];
  var closed = false;

  @override
  void fadeVolume(double to, Duration time) {
    volume = to;
    fades.add((to, time));
  }

  @override
  AudioVoice play(
    AudioClip clip, {
    double volume = 1,
    double pan = 0,
    bool looping = false,
    Duration startAt = Duration.zero,
  }) {
    if (_audio.failPlay) throw StateError('No voice');
    final voice = FakeVoice(
      (clip as FakeClip).path,
      clock.now(),
      volume: volume,
      pan: pan,
      looping: looping,
      startAt: startAt,
    );
    voices.add(voice);
    return voice;
  }

  @override
  void close() {
    closed = true;
    if (_audio.failClose) throw StateError('Bus close');
  }
}

class FakeVoice implements AudioVoice {
  FakeVoice(
    this.path,
    this.at, {
    required this.volume,
    required this.pan,
    required this.looping,
    required this.startAt,
  });

  final String path;
  final DateTime at;
  final double pan;
  final bool looping;
  final Duration startAt;
  double volume;
  final fades = <(double, Duration)>[];
  Duration? stoppedAfter;

  @override
  void fadeVolume(double to, Duration time) {
    volume = to;
    fades.add((to, time));
  }

  @override
  void stopAfter(Duration time) => stoppedAfter = time;
}
