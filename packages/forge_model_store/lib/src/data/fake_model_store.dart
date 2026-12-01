import 'dart:async';

import 'package:forge_core/forge_core.dart';

import '../domain/model_entry.dart';
import '../domain/model_state.dart';
import '../domain/model_store.dart';
import 'model_state_book.dart';

/// In-memory [ModelStore] for tests and builds without the plugin. A download
/// stays [Downloading] until the test moves it with [advance], [finish] or
/// [fail].
class FakeModelStore implements ModelStore {
  final _book = ModelStateBook();
  final _entries = <String, ModelEntry>{};

  /// Returned by [download] until cleared, e.g. `UnknownFailure()`; the
  /// model then reads [Failed], as when the real store's download fails.
  Failure? downloadFailure;

  /// Returned by [pause] until cleared, as when the server cannot resume.
  Failure? pauseFailure;

  @override
  Future<Result<void>> initialize() async => const Ok(null);

  @override
  Stream<Map<String, ModelState>> watch() => _book.watch();

  /// Puts [entry] in [Installed], as if an earlier launch had downloaded it.
  void install(ModelEntry entry) {
    _entries[entry.id] = entry;
    _book.set(entry.id, _installed(entry));
  }

  /// Sets the progress of a running download to [fraction], 0 to 1.
  void advance(String id, double fraction) {
    final entry = _entries[id]!;
    _book.set(
      id,
      Downloading((entry.totalBytes * fraction).round(), entry.totalBytes),
    );
  }

  /// Completes a download.
  void finish(String id) => _book.set(id, _installed(_entries[id]!));

  void fail(String id, Failure failure) => _book.set(id, Failed(failure));

  @override
  Future<Result<void>> download(ModelEntry entry) async {
    final id = entry.id;
    switch (_book.of(id)) {
      case Installed() || Downloading() || Verifying():
        return const Ok(null);
      case Paused():
        return resume(id);
      case NotInstalled() || Failed():
    }
    _entries[id] = entry;
    if (downloadFailure case final failure?) {
      _book.set(id, Failed(failure));
      return Err(failure);
    }
    _book.set(id, Downloading(0, entry.totalBytes));
    return const Ok(null);
  }

  @override
  Future<Result<void>> pause(String id) async {
    if (pauseFailure case final failure?) return Err(failure);
    if (_book.of(id) case Downloading(:final received, :final total)) {
      _book.set(id, Paused(received, total));
      return const Ok(null);
    }
    return const Err(ValidationFailure('Not downloading'));
  }

  @override
  Future<Result<void>> resume(String id) async {
    if (_book.of(id) case Paused(:final received, :final total)) {
      _book.set(id, Downloading(received, total));
      return const Ok(null);
    }
    return const Err(ValidationFailure('Not paused'));
  }

  @override
  Future<Result<void>> cancel(String id) async {
    if (_book.of(id) is! Installed) _book.set(id, const NotInstalled());
    return const Ok(null);
  }

  @override
  Future<Result<void>> delete(String id) async {
    _book.set(id, const NotInstalled());
    return const Ok(null);
  }

  @override
  Future<Result<int>> usedBytes() async => Ok(
    _entries.values
        .where((e) => _book.of(e.id) is Installed)
        .fold<int>(0, (sum, e) => sum + e.totalBytes),
  );

  @override
  String? pathOf(String id) => switch (_book.of(id)) {
    Installed(:final path) => path,
    _ => null,
  };

  static Installed _installed(ModelEntry e) => Installed(
    '/models/${e.id}/model.${e.format.name}',
    e.totalBytes,
    projectorPath: e.projector == null
        ? null
        : '/models/${e.id}/projector.gguf',
  );
}
