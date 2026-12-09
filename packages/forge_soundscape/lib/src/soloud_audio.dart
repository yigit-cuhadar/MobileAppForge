import 'package:flutter_soloud/flutter_soloud.dart';
import 'package:forge_core/forge_core.dart';

import 'soundscape_audio.dart';

/// [SoundscapeAudio] over flutter_soloud's one global engine.
///
/// It inits the engine if nobody has and leaves its global volume alone.
/// It does not touch the OS audio session (flutter_soloud does not
/// either): that is `SoundscapeSession`'s.
///
/// A streamed file (`LoadMode.disk`) is decoded as it plays, by each voice
/// on its own; the others are decoded whole into memory as 32-bit floats
/// (`LoadMode.memory`), 10 MB for 28 s of 44.1 kHz stereo. Each voice of a
/// streamed file opens it again, so the file must stay readable while the
/// phone is locked. flutter_soloud reports a file it cannot open, missing
/// or unreadable, as not found: it becomes a `NotFoundFailure`.
class SoloudAudio implements SoundscapeAudio {
  /// Room for many layers, each a bus, two takes crossfading or a few
  /// overlapping one-shots; the engine's default is 16.
  static const _maxVoices = 64;

  /// flutter_soloud's default idle timeout.
  static const _idleTimeout = Duration(milliseconds: 500);

  SoLoud get _soloud => SoLoud.instance;

  @override
  Future<void> start() async {
    if (!_soloud.isInitialized) await _soloud.init();
    _soloud
      ..setMaxActiveVoiceCount(_maxVoices)
      ..setAudioDeviceIdleTimeout(null);
  }

  @override
  Future<void> idle() async {
    _soloud.setAudioDeviceIdleTimeout(_idleTimeout);
    // Without this the device runs on for the timeout, and deactivating
    // the session meanwhile fails on iOS (busy). A no-op while the app's
    // other sounds play.
    await _soloud.stopAudioDevice();
  }

  @override
  Future<AudioClip> load(String path, {required bool streamed}) async {
    final AudioSource source;
    try {
      source = await _soloud.loadFile(
        path,
        mode: streamed ? LoadMode.disk : LoadMode.memory,
      );
    } on SoLoudFileNotFoundException catch (e) {
      throw _notFound(path, e);
    }
    return _Clip(path, source, _soloud.getLength(source));
  }

  @override
  Future<void> unload(AudioClip clip) =>
      _soloud.disposeSource((clip as _Clip).source);

  @override
  AudioBus openBus(double volume) {
    final bus = Bus();
    try {
      bus.playOnEngine(volume: volume);
    } catch (_) {
      bus.dispose();
      rethrow;
    }
    return _Bus(bus);
  }
}

NotFoundFailure _notFound(String path, SoLoudFileNotFoundException e) =>
    NotFoundFailure(
      'Sound file cannot be opened (missing or unreadable): '
      '$path',
      e,
    );

class _Clip implements AudioClip {
  _Clip(this.path, this.source, this.length);

  final String path;
  final AudioSource source;

  @override
  final Duration length;
}

class _Bus implements AudioBus {
  _Bus(this._bus);

  final Bus _bus;

  @override
  void fadeVolume(double to, Duration time) =>
      SoLoud.instance.fadeVolume(_bus.soundHandle!, to, time);

  @override
  AudioVoice play(
    AudioClip clip, {
    double volume = 1,
    double pan = 0,
    bool looping = false,
    Duration startAt = Duration.zero,
  }) {
    final seek = startAt > Duration.zero;
    clip as _Clip;
    final SoundHandle handle;
    try {
      handle = _bus.play(
        clip.source,
        volume: volume,
        pan: pan,
        looping: looping,
        paused: seek,
      );
    } on SoLoudFileNotFoundException catch (e) {
      throw _notFound(clip.path, e);
    }
    if (seek) {
      SoLoud.instance
        ..seek(handle, startAt)
        ..setPause(handle, false);
    }
    return _Voice(handle);
  }

  @override
  void close() => _bus.dispose();
}

class _Voice implements AudioVoice {
  _Voice(this._handle);

  final SoundHandle _handle;

  @override
  void fadeVolume(double to, Duration time) =>
      SoLoud.instance.fadeVolume(_handle, to, time);

  @override
  void stopAfter(Duration time) => SoLoud.instance.scheduleStop(_handle, time);
}
