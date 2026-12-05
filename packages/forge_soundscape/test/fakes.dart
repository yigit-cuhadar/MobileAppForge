import 'package:clock/clock.dart';
import 'package:forge_soundscape/forge_soundscape.dart';
import 'package:forge_soundscape/src/soundscape_audio.dart';

class FakeSession implements SoundscapeSession {
  final calls = <String>[];
  Object? failActivate;

  @override
  Future<void> activate() async {
    calls.add('activate');
    if (failActivate case final error?) throw error;
  }

  @override
  Future<void> deactivate() async => calls.add('deactivate');
}

class FakeAudio implements SoundscapeAudio {
  FakeAudio(this.session);

  final FakeSession session;
  final failing = <String>{};
  final loads = <String>[];
  final loaded = <String>[];
  final buses = <FakeBus>[];
  final master = <(double, Duration)>[];
  var running = false;

  /// The session's calls and this audio's, in order.
  List<String> get calls => session.calls;

  double get masterVolume => master.last.$1;

  List<FakeBus> get openBuses => [
    for (final b in buses)
      if (!b.closed) b,
  ];

  @override
  Future<void> start() async {
    calls.add('start');
    running = true;
  }

  @override
  void idle() {
    calls.add('idle');
    running = false;
  }

  @override
  Future<AudioClip> load(String asset) async {
    loads.add(asset);
    if (failing.contains(asset)) throw StateError('No $asset');
    loaded.add(asset);
    return FakeClip(asset, const Duration(seconds: 30));
  }

  @override
  Future<void> unload(AudioClip clip) async =>
      loaded.remove((clip as FakeClip).asset);

  @override
  AudioBus openBus(double volume) {
    final bus = FakeBus(volume);
    buses.add(bus);
    return bus;
  }

  @override
  void fadeMaster(double to, Duration time) => master.add((to, time));
}

class FakeClip implements AudioClip {
  FakeClip(this.asset, this.length);

  final String asset;

  @override
  final Duration length;
}

class FakeBus implements AudioBus {
  FakeBus(this.volume);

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
    final voice = FakeVoice(
      (clip as FakeClip).asset,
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
  void close() => closed = true;
}

class FakeVoice implements AudioVoice {
  FakeVoice(
    this.asset,
    this.at, {
    required this.volume,
    required this.pan,
    required this.looping,
    required this.startAt,
  });

  final String asset;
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
