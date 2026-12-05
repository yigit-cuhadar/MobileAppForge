import 'soloud_audio.dart' show SoloudAudio;

/// The audio engine under `SoundscapeEngine`: buses, voices and fades.
/// [SoloudAudio] is the real one; tests drive the engine with a fake.
abstract interface class SoundscapeAudio {
  /// Readies the engine and keeps the output device running between
  /// sounds, so a scatter layer's silences do not let the OS suspend the
  /// app in the background.
  Future<void> start();

  /// Lets the output device stop when nothing plays.
  void idle();

  /// Loads an asset into memory.
  Future<AudioClip> load(String asset);

  Future<void> unload(AudioClip clip);

  /// A new mixing bus at [volume].
  AudioBus openBus(double volume);

  /// Fades the volume of everything the engine plays.
  void fadeMaster(double to, Duration time);
}

/// A loaded sound.
abstract interface class AudioClip {
  Duration get length;
}

/// One layer's mixing bus: its volume is the layer's.
abstract interface class AudioBus {
  void fadeVolume(double to, Duration time);

  /// Plays [clip] through this bus from [startAt].
  AudioVoice play(
    AudioClip clip, {
    double volume = 1,
    double pan = 0,
    bool looping = false,
    Duration startAt = Duration.zero,
  });

  /// Stops the bus and every voice in it.
  void close();
}

/// One playing sound.
abstract interface class AudioVoice {
  void fadeVolume(double to, Duration time);

  /// Stops the voice after [time].
  void stopAfter(Duration time);
}
