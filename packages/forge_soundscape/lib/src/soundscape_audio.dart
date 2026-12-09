import 'clip_cache.dart' show ClipCache;
import 'soloud_audio.dart' show SoloudAudio;

/// The audio engine under `SoundscapeEngine`: buses, voices and fades.
/// [SoloudAudio] is the real one; tests drive the engine with a fake.
abstract interface class SoundscapeAudio {
  /// Readies the engine and keeps the output device running between
  /// sounds, so a scatter layer's silences do not let the OS suspend the
  /// app in the background.
  Future<void> start();

  /// Lets the output device stop when nothing plays, and stops it now
  /// unless another sound plays; done once it has stopped, so the OS
  /// session can then be deactivated (iOS refuses while output runs).
  Future<void> idle();

  /// Loads the file at [path]: decoded whole into memory, or, when
  /// [streamed], read from disk as it plays. Each load is a sound of its
  /// own: [ClipCache] loads a file once for all its users. A file that
  /// cannot be opened (missing or unreadable) throws a `NotFoundFailure`.
  Future<AudioClip> load(String path, {required bool streamed});

  Future<void> unload(AudioClip clip);

  /// A new mixing bus at [volume].
  AudioBus openBus(double volume);
}

/// A loaded sound.
abstract interface class AudioClip {
  Duration get length;
}

/// One layer's mixing bus: its volume is the layer's.
abstract interface class AudioBus {
  void fadeVolume(double to, Duration time);

  /// Plays [clip] through this bus from [startAt]. A streamed clip whose
  /// file cannot be opened (missing or unreadable) throws a
  /// `NotFoundFailure`; a voice already playing it plays on.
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
