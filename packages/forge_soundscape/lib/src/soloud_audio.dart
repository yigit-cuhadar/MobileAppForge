import 'package:flutter_soloud/flutter_soloud.dart';

import 'soundscape_audio.dart';

/// [SoundscapeAudio] over flutter_soloud's one global engine.
///
/// It inits the engine if nobody has and leaves its global volume alone.
/// It does not touch the OS audio session (flutter_soloud does not
/// either): that is `SoundscapeSession`'s.
///
/// A streamed file (`LoadMode.disk`) is decoded as it plays, by each voice
/// on its own; the others are decoded whole into memory as 32-bit floats
/// (`LoadMode.memory`), 10 MB for 28 s of 44.1 kHz stereo.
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
  Future<AudioClip> load(String asset, {required bool streamed}) async {
    final source = await _soloud.loadAsset(
      asset,
      mode: streamed ? LoadMode.disk : LoadMode.memory,
    );
    return _Clip(source, _soloud.getLength(source));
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

class _Clip implements AudioClip {
  _Clip(this.source, this.length);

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
    final handle = _bus.play(
      (clip as _Clip).source,
      volume: volume,
      pan: pan,
      looping: looping,
      paused: seek,
    );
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
