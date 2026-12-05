import 'soundscape_audio.dart';

/// Shares one loaded clip per asset among the layers using it, and unloads
/// it when the last one releases it: flutter_soloud gives the same sound
/// for a second load of a file, so unloading one copy would silence all.
class ClipCache {
  ClipCache(this._audio);

  final SoundscapeAudio _audio;
  final _entries = <String, _Entry>{};

  /// The clip of [asset], loaded if no one holds it. Each successful
  /// acquire is released once.
  Future<AudioClip> acquire(String asset) async {
    final entry = _entries.putIfAbsent(asset, () => _Entry(_audio.load(asset)));
    entry.users++;
    try {
      return await entry.clip;
    } catch (_) {
      // A failed load is forgotten once its waiters are told, so the next
      // acquire tries again.
      if (--entry.users == 0 && identical(_entries[asset], entry)) {
        _entries.remove(asset);
      }
      rethrow;
    }
  }

  Future<void> release(String asset) async {
    final entry = _entries[asset];
    if (entry == null || --entry.users > 0) return;
    _entries.remove(asset);
    await _audio.unload(await entry.clip);
  }
}

class _Entry {
  _Entry(this.clip);

  final Future<AudioClip> clip;
  var users = 0;
}
