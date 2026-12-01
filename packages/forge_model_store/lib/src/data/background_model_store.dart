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
/// deleted. Each attempt names its tasks `<id>:<kind>:<stamp>`, so updates
/// of an earlier attempt are told apart and dropped.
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

  /// Task ids of attempts that were dropped: their late updates must not
  /// bring the model back.
  final _dismissed = <String>{};
  var _installed = <String, InstalledModel>{};
  var _lastStamp = 0;
  late final Directory _root;
  late final ModelIndex _index;

  @override
  Future<Result<void>> initialize() => guard(() async {
    final support = await _supportDirectory();
    _root = Directory('${support.path}/models');
    await _root.create(recursive: true);
    _index = ModelIndex(File('${support.path}/model_store.json'));
    final stored = await _index.read();
    _installed = {
      for (final e in stored.installed.entries)
        if (await _filesExist(e.key, e.value)) e.key: e.value,
    };
    for (final id in _installed.keys) {
      _book.set(id, _installedState(id));
    }
    if (_installed.length != stored.installed.length) await _write();

    // Updates that race the start are held back, so the records of earlier
    // launches are applied first and only for each model's newest attempt.
    var restoring = true;
    final early = <DownloadUpdate>[];
    _engine.updates.listen((u) => restoring ? early.add(u) : _onUpdate(u));
    final records = await _engine.start();
    restoring = false;
    await _restore([
      for (final r in records)
        if (r.status == DownloadStatus.paused && r.progress == null)
          DownloadUpdate(
            taskId: r.taskId,
            metaData: r.metaData,
            status: r.status,
            progress: stored.paused[r.taskId],
          )
        else
          r,
      ...early,
    ]);
    await _deleteOrphans();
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
    final active = _Active(entry);
    final result = await guard(() async {
      await _deleteFolder(id);
      await Directory('${_root.path}/$id').create(recursive: true);
      final stamp = _nextStamp();
      for (final kind in active.files.keys) {
        active.taskIds[kind] = '$id:$kind:$stamp';
      }
      _active[id] = active;
      _set(id, Downloading(0, entry.totalBytes));
      for (final kind in active.files.keys) {
        if (!await _engine.enqueue(_jobOf(active, kind))) {
          throw const UnknownFailure('The download could not be queued');
        }
      }
    });
    if (result case Err(:final failure)) await _fail(id, failure, active);
    return result;
  }

  @override
  Future<Result<void>> pause(String id) => guard(() async {
    final active = _active[id];
    if (_book.of(id) is! Downloading || active == null) {
      throw const ValidationFailure('Not downloading');
    }
    final pending = [
      for (final e in active.files.entries)
        if (!e.value.done) active.taskIds[e.key]!,
    ];
    for (final taskId in pending) {
      if (!await _engine.canPause(taskId)) {
        throw const ValidationFailure('This download cannot be paused');
      }
    }
    var paused = false;
    for (final taskId in pending) {
      if (await _engine.pause(taskId)) paused = true;
    }
    if (!paused) {
      throw const ValidationFailure('This download cannot be paused');
    }
    _set(id, Paused(active.received, active.entry.totalBytes));
  });

  @override
  Future<Result<void>> resume(String id) => guard(() async {
    final active = _active[id];
    if (_book.of(id) is! Paused || active == null) {
      throw const ValidationFailure('Not paused');
    }
    for (final e in active.files.entries) {
      if (e.value.done) continue;
      if (!await _engine.resume(active.taskIds[e.key]!)) {
        // Nothing to resume from: a new task starts the file over.
        final old = active.taskIds[e.key]!;
        _dismissed.add(old);
        await _engine.cancel(old);
        e.value.fraction = 0;
        active.taskIds[e.key] = '$id:${e.key}:${_nextStamp()}';
        if (!await _engine.enqueue(_jobOf(active, e.key))) {
          throw const UnknownFailure('The download could not be queued');
        }
      }
    }
    _set(id, Downloading(active.received, active.entry.totalBytes));
  });

  @override
  Future<Result<void>> cancel(String id) => guard(() async {
    if (_book.of(id) is Installed) return;
    await _drop(id);
  });

  @override
  Future<Result<void>> delete(String id) => guard(() async {
    await _drop(id);
    if (_installed.remove(id) != null) await _write();
  });

  @override
  Future<Result<int>> usedBytes() async =>
      Ok(_installed.values.fold<int>(0, (sum, m) => sum + m.bytes));

  Future<void> _drop(String id) async {
    final active = _active.remove(id);
    await _endTasks(active);
    await _deleteFolder(id);
    if (_active[id] == null) _set(id, const NotInstalled());
  }

  /// Does nothing when a newer attempt has taken [active]'s place.
  Future<void> _fail(String id, Failure failure, _Active active) async {
    if (_active[id] != active) return;
    _active.remove(id);
    await _endTasks(active);
    await _deleteFolder(id);
    if (_active[id] == null) _set(id, Failed(failure));
  }

  Future<void> _endTasks(_Active? active) async {
    for (final taskId in active?.taskIds.values ?? const <String>[]) {
      _dismissed.add(taskId);
      await _engine.cancel(taskId);
    }
  }

  Future<void> _restore(List<DownloadUpdate> updates) async {
    final newest = <String, int>{};
    for (final u in updates) {
      if (_parseTaskId(u.taskId) case (final id, _, final stamp)?) {
        if (stamp > (newest[id] ?? -1)) newest[id] = stamp;
      }
    }
    for (final u in updates) {
      final parsed = _parseTaskId(u.taskId);
      if (parsed == null) continue;
      final (id, _, stamp) = parsed;
      if (stamp != newest[id]) {
        _dismissed.add(u.taskId);
        await _engine.cancel(u.taskId);
      } else if (_book.of(id) is Installed) {
        // Installed, but the record outlived the kill.
        await _engine.forget(u.taskId);
      } else {
        _onUpdate(u);
      }
    }
  }

  /// Folders nobody owns: left by a failed cleanup or a kill.
  Future<void> _deleteOrphans() async {
    await for (final e in _root.list()) {
      final id = e.uri.pathSegments.lastWhere((s) => s.isNotEmpty);
      if (e is Directory &&
          !_installed.containsKey(id) &&
          !_active.containsKey(id)) {
        await e.delete(recursive: true);
      }
    }
  }

  void _onUpdate(DownloadUpdate u) {
    final parsed = _parseTaskId(u.taskId);
    if (parsed == null || _dismissed.contains(u.taskId)) return;
    final (id, kind, _) = parsed;
    if (_book.of(id) case Installed() || Verifying()) return;
    var active = _active[id];
    if (active == null) {
      final entry = _entryOf(u.metaData);
      if (entry == null || entry.id != id) return;
      active = _active[id] = _Active(entry);
      _set(id, Downloading(0, entry.totalBytes));
    }
    final file = active.files[kind];
    if (file == null) return;
    // A restored attempt learns its task ids from its updates.
    if ((active.taskIds[kind] ??= u.taskId) != u.taskId) return;
    if (u.progress != null) file.fraction = u.progress!;
    final total = active.entry.totalBytes;
    switch (u.status) {
      case DownloadStatus.complete:
        file.done = true;
        file.fraction = 1;
        if (active.files.values.every((f) => f.done)) {
          unawaited(_verify(id, active));
          return;
        }
      case DownloadStatus.failed:
        unawaited(
          _fail(id, const NetworkFailure('The download failed'), active),
        );
        return;
      case DownloadStatus.canceled:
        unawaited(
          _fail(id, const UnknownFailure('The download was stopped'), active),
        );
        return;
      case DownloadStatus.paused:
        _set(id, Paused(active.received, total));
        return;
      case DownloadStatus.enqueued || DownloadStatus.running:
        // A task the system restarted, such as after Android's nine-minute
        // limit, runs again.
        _set(id, Downloading(active.received, total));
        return;
      case null:
    }
    if (_book.of(id) is! Paused) _set(id, Downloading(active.received, total));
  }

  Future<void> _verify(String id, _Active active) async {
    _set(id, const Verifying());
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
            active,
          );
          return;
        }
      }
      _installed[id] = InstalledModel(
        model: _fileName(entry, _model),
        projector: entry.projector == null
            ? null
            : _fileName(entry, _projector),
        bytes: entry.totalBytes,
      );
      await _write();
      if (_active[id] != active) return;
      _active.remove(id);
      for (final taskId in active.taskIds.values) {
        await _engine.forget(taskId);
      }
      _book.set(id, _installedState(id));
    } on Object catch (error, stack) {
      Log.e('BackgroundModelStore', 'Verifying $id failed', error, stack);
      _installed.remove(id);
      await _fail(id, UnknownFailure('$error'), active);
    }
  }

  /// Sets the state; a pause's progress is written down, as the plugin
  /// forgets it.
  void _set(String id, ModelState state) {
    final touchesPause = _book.of(id) is Paused || state is Paused;
    _book.set(id, state);
    if (touchesPause) unawaited(_writeQuietly());
  }

  Future<void> _write() => _index.write(_installed, {
    for (final a in _active.values)
      if (_book.of(a.entry.id) is Paused)
        for (final e in a.files.entries)
          if (!e.value.done && a.taskIds[e.key] != null)
            a.taskIds[e.key]!: e.value.fraction,
  });

  Future<void> _writeQuietly() async {
    try {
      await _write();
    } on Object catch (error, stack) {
      Log.e('BackgroundModelStore', 'Could not write the index', error, stack);
    }
  }

  DownloadJob _jobOf(_Active active, String kind) {
    final entry = active.entry;
    final file = kind == _model ? entry.file : entry.projector!;
    return DownloadJob(
      taskId: active.taskIds[kind]!,
      url: file.url,
      directory: 'models/${entry.id}',
      filename: _fileName(entry, kind),
      metaData: jsonEncode(entry.toJson()),
    );
  }

  int _nextStamp() {
    final now = DateTime.now().microsecondsSinceEpoch;
    return _lastStamp = now > _lastStamp ? now : _lastStamp + 1;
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

  static (String, String, int)? _parseTaskId(String taskId) {
    final parts = taskId.split(':');
    final stamp = parts.length == 3 ? int.tryParse(parts[2]) : null;
    return stamp == null ? null : (parts[0], parts[1], stamp);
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

  /// By kind; the current attempt's.
  final taskIds = <String, String>{};

  int get received => files.values
      .fold(0.0, (sum, f) => sum + f.fraction.clamp(0.0, 1.0) * f.bytes)
      .round();
}
