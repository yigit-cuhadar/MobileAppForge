import 'soundscape_audio.dart';

/// Shares one loaded clip per path among the layers using it, and unloads
/// it when the last one releases it: flutter_soloud loads a file again as
/// a sound of its own, decoding it again when in memory.
class ClipCache {
  ClipCache(this._audio);

  final SoundscapeAudio _audio;
  final _entries = <String, _Entry>{};

  /// The clip of [path], loaded ([SoundscapeAudio.load]) if no one holds
  /// it; a holder's clip is shared whatever [streamed] says. Each
  /// successful acquire is released once.
  Future<AudioClip> acquire(String path, {required bool streamed}) async {
    final entry = _entries.putIfAbsent(
      path,
      () => _Entry(_audio.load(path, streamed: streamed)),
    );
    entry.users++;
    try {
      return await entry.clip;
    } catch (_) {
      // A failed load is forgotten once its waiters are told, so the next
      // acquire tries again.
      if (--entry.users == 0 && identical(_entries[path], entry)) {
        _entries.remove(path);
      }
      rethrow;
    }
  }

  Future<void> release(String path) async {
    final entry = _entries[path];
    if (entry == null || --entry.users > 0) return;
    _entries.remove(path);
    await _audio.unload(await entry.clip);
  }
}

class _Entry {
  _Entry(this.clip);

  final Future<AudioClip> clip;
  var users = 0;
}
