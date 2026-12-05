import 'package:flutter_soloud/flutter_soloud.dart';

import 'soundscape_audio.dart';

/// [SoundscapeAudio] over flutter_soloud's one global engine.
///
/// It inits the engine if nobody has, and owns its global volume while
/// playing. It does not touch the OS audio session (flutter_soloud does
/// not either): that is `SoundscapeSession`'s.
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
  void idle() => _soloud.setAudioDeviceIdleTimeout(_idleTimeout);

  @override
  Future<AudioClip> load(String asset) async {
    final source = await _soloud.loadAsset(asset);
    return _Clip(source, _soloud.getLength(source));
  }

  @override
  Future<void> unload(AudioClip clip) =>
      _soloud.disposeSource((clip as _Clip).source);

  @override
  AudioBus openBus(double volume) {
    final bus = Bus()..playOnEngine(volume: volume);
    return _Bus(bus);
  }

  @override
  void fadeMaster(double to, Duration time) => time == Duration.zero
      ? _soloud.setGlobalVolume(to)
      : _soloud.fadeGlobalVolume(to, time);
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
