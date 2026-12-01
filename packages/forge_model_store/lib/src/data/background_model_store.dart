import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:forge_core/forge_core.dart';

import '../domain/model_entry.dart';
import '../domain/model_state.dart';
import '../domain/model_store.dart';
import 'download_engine.dart';
import 'file_hash.dart';
import 'model_index.dart';
import 'model_state_book.dart';

const _model = 'model';
const _projector = 'projector';

/// Files live in `models/<id>/` of the app support directory. A model is
/// [Installed] only once every file matches its sha256; anything else is
/// deleted.
class BackgroundModelStore implements ModelStore {
  BackgroundModelStore({
    required this._engine,
    required this._supportDirectory,
    this._hasher = sha256OfFile,
  });

  final DownloadEngine _engine;
  final Future<Directory> Function() _supportDirectory;
  final FileHasher _hasher;

  final _book = ModelStateBook();
  final _active = <String, _Active>{};

  /// Ids dropped in this session: late updates of their old tasks must not
  /// bring them back.
  final _dismissed = <String>{};
  var _installed = <String, InstalledModel>{};
  late final Directory _root;
  late final ModelIndex _index;

  @override
  Future<Result<void>> initialize() => guard(() async {
    final support = await _supportDirectory();
    _root = Directory('${support.path}/models');
    await _root.create(recursive: true);
    _index = ModelIndex(File('${_root.path}/index.json'));
    final stored = await _index.read();
    _installed = {
      for (final e in stored.entries)
        if (await _filesExist(e.key, e.value)) e.key: e.value,
    };
    if (_installed.length != stored.length) await _index.write(_installed);
    for (final id in _installed.keys) {
      _book.set(id, _installedState(id));
    }
    _engine.updates.listen(_onUpdate);
    for (final u in await _engine.start()) {
      if (!_active.containsKey(_parseTaskId(u.taskId)?.$1)) _onUpdate(u);
    }
  });

  @override
  Stream<Map<String, ModelState>> watch() => _book.watch();

  @override
  String? pathOf(String id) => switch (_book.of(id)) {
    Installed(:final path) => path,
    _ => null,
  };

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
    final result = await guard(() async {
      _dismissed.remove(id);
      await _deleteFolder(id);
      await Directory('${_root.path}/$id').create(recursive: true);
      final active = _active[id] = _Active(entry);
      _book.set(id, Downloading(0, entry.totalBytes));
      for (final kind in active.files.keys) {
        if (!await _engine.enqueue(_jobOf(active, kind))) {
          throw const UnknownFailure('The download could not be queued');
        }
      }
    });
    if (result case Err(:final failure)) await _fail(id, failure);
    return result;
  }

  @override
  Future<Result<void>> pause(String id) => guard(() async {
    final active = _active[id];
    if (_book.of(id) is! Downloading || active == null) {
      throw const ValidationFailure('Not downloading');
    }
    var paused = false;
    for (final e in active.files.entries) {
      if (!e.value.done && await _engine.pause(_taskId(id, e.key))) {
        paused = true;
      }
    }
    if (!paused) {
      throw const ValidationFailure('This download cannot be paused');
    }
    _book.set(id, Paused(active.received, active.entry.totalBytes));
  });

  @override
  Future<Result<void>> resume(String id) => guard(() async {
    final active = _active[id];
    if (_book.of(id) is! Paused || active == null) return;
    for (final e in active.files.entries) {
      if (e.value.done) continue;
      if (!await _engine.resume(_taskId(id, e.key))) {
        // Nothing to resume from, so start the file over.
        e.value.fraction = 0;
        if (!await _engine.enqueue(_jobOf(active, e.key))) {
          throw const UnknownFailure('The download could not be queued');
        }
      }
    }
    _book.set(id, Downloading(active.received, active.entry.totalBytes));
  });

  @override
  Future<Result<void>> cancel(String id) => guard(() async {
    if (_book.of(id) is Installed) return;
    await _drop(id);
  });

  @override
  Future<Result<void>> delete(String id) => guard(() async {
    await _drop(id);
    if (_installed.remove(id) != null) await _index.write(_installed);
  });

  @override
  Future<Result<int>> usedBytes() => guard(() async {
    var total = 0;
    await for (final e in _root.list(recursive: true)) {
      if (e is File && !e.path.endsWith('/index.json')) {
        total += await e.length();
      }
    }
    return total;
  });

  Future<void> _drop(String id) async {
    final active = _active.remove(id);
    _dismissed.add(id);
    _book.set(id, const NotInstalled());
    for (final kind in active?.files.keys ?? const <String>[]) {
      await _engine.cancel(_taskId(id, kind));
    }
    await _deleteFolder(id);
  }

  Future<void> _fail(String id, Failure failure) async {
    final active = _active.remove(id);
    _dismissed.add(id);
    for (final kind in active?.files.keys ?? const <String>[]) {
      await _engine.cancel(_taskId(id, kind));
    }
    await _deleteFolder(id);
    _book.set(id, Failed(failure));
  }

  void _onUpdate(DownloadUpdate u) {
    final parsed = _parseTaskId(u.taskId);
    if (parsed == null) return;
    final (id, kind) = parsed;
    if (_book.of(id) case Installed() || Verifying()) return;
    var active = _active[id];
    if (active == null) {
      final entry = _dismissed.contains(id) ? null : _entryOf(u.metaData);
      if (entry == null || entry.id != id) return;
      active = _active[id] = _Active(entry);
      _book.set(id, Downloading(0, entry.totalBytes));
    }
    final file = active.files[kind];
    if (file == null) return;
    if (u.progress != null) file.fraction = u.progress!;
    switch (u.status) {
      case DownloadStatus.complete:
        file.done = true;
        file.fraction = 1;
        if (active.files.values.every((f) => f.done)) {
          unawaited(_verify(id, active));
          return;
        }
      case DownloadStatus.failed:
        unawaited(_fail(id, const NetworkFailure('The download failed')));
        return;
      case DownloadStatus.canceled:
        unawaited(_fail(id, const UnknownFailure('The download was stopped')));
        return;
      case DownloadStatus.paused:
        _book.set(id, Paused(active.received, active.entry.totalBytes));
        return;
      case DownloadStatus.enqueued || DownloadStatus.running:
        if (_book.of(id) is Paused) break;
      case null:
    }
    if (_book.of(id) is! Paused) {
      _book.set(id, Downloading(active.received, active.entry.totalBytes));
    }
  }

  Future<void> _verify(String id, _Active active) async {
    _book.set(id, const Verifying());
    try {
      final entry = active.entry;
      for (final e in active.files.entries) {
        final expected =
            (e.key == _model ? entry.file : entry.projector!).sha256;
        final actual = await _hasher(_pathOf(id, _fileName(entry, e.key)));
        if (_active[id] != active) return;
        if (actual != expected) {
          await _fail(
            id,
            ChecksumFailure('${e.key} does not match its sha256'),
          );
          return;
        }
      }
      final installed = InstalledModel(
        model: _fileName(entry, _model),
        projector: entry.projector == null
            ? null
            : _fileName(entry, _projector),
        bytes: entry.totalBytes,
      );
      _installed[id] = installed;
      await _index.write(_installed);
      _active.remove(id);
      for (final kind in active.files.keys) {
        await _engine.forget(_taskId(id, kind));
      }
      _book.set(id, _installedState(id));
    } on Object catch (error, stack) {
      Log.e('BackgroundModelStore', 'Verifying $id failed', error, stack);
      if (_active[id] == active) await _fail(id, UnknownFailure('$error'));
    }
  }

  DownloadJob _jobOf(_Active active, String kind) {
    final entry = active.entry;
    final file = kind == _model ? entry.file : entry.projector!;
    return DownloadJob(
      taskId: _taskId(entry.id, kind),
      url: file.url,
      directory: 'models/${entry.id}',
      filename: _fileName(entry, kind),
      metaData: jsonEncode(entry.toJson()),
    );
  }

  Installed _installedState(String id) {
    final m = _installed[id]!;
    return Installed(
      _pathOf(id, m.model),
      m.bytes,
      projectorPath: m.projector == null ? null : _pathOf(id, m.projector!),
    );
  }

  Future<bool> _filesExist(String id, InstalledModel m) async {
    for (final name in [m.model, ?m.projector]) {
      if (!await File(_pathOf(id, name)).exists()) return false;
    }
    return true;
  }

  Future<void> _deleteFolder(String id) async {
    final dir = Directory('${_root.path}/$id');
    if (await dir.exists()) await dir.delete(recursive: true);
  }

  String _pathOf(String id, String name) => '${_root.path}/$id/$name';

  static String _fileName(ModelEntry entry, String kind) => kind == _model
      ? 'model.${entry.format.name}'
      : 'projector.${ModelFormat.gguf.name}';

  static String _taskId(String id, String kind) => '$id:$kind';

  static (String, String)? _parseTaskId(String taskId) {
    final i = taskId.lastIndexOf(':');
    return i < 0 ? null : (taskId.substring(0, i), taskId.substring(i + 1));
  }

  static ModelEntry? _entryOf(String metaData) {
    try {
      return ModelEntry.tryFromJson(jsonDecode(metaData));
    } on FormatException {
      return null;
    }
  }
}

class _FileProgress {
  _FileProgress(this.bytes);

  final int bytes;
  double fraction = 0;
  bool done = false;
}

class _Active {
  _Active(this.entry)
    : files = {
        _model: _FileProgress(entry.file.bytes),
        if (entry.projector != null)
          _projector: _FileProgress(entry.projector!.bytes),
      };

  final ModelEntry entry;
  final Map<String, _FileProgress> files;

  int get received => files.values
      .fold(0.0, (sum, f) => sum + f.fraction.clamp(0.0, 1.0) * f.bytes)
      .round();
}
