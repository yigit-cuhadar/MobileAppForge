import 'dart:async';
import 'dart:collection';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:firebase_storage/firebase_storage.dart' show FirebaseException;
import 'package:forge_core/forge_core.dart';
import 'package:forge_device/forge_device.dart';
import 'package:forge_firebase/forge_firebase.dart';
import 'package:path_provider/path_provider.dart';

import '../domain/remote_asset.dart';
import '../domain/remote_asset_repository.dart';
import 'asset_files.dart';

/// Keeps assets in a folder of the app's Application Support directory,
/// which iOS does not purge as it does caches, left out of the device's
/// backup, each named by its hash ([RemoteAsset.fileName]). A file gets
/// that name only once it is whole and checked; until then it is a `.part`
/// beside it. The catalogs are kept there too, as `.catalog.<path>`.
class CachedRemoteAssetRepository implements RemoteAssetRepository {
  /// [folder] names the folder, one per kind of asset an app keeps.
  CachedRemoteAssetRepository(
    this._files,
    this._exclusion, {
    required String folder,
  }) : _folderName = folder;

  final AssetFiles _files;
  final BackupExclusion _exclusion;
  final String _folderName;

  static const _concurrency = 3;
  static const _catalogPrefix = '.catalog.';

  /// Downloads by hash that a call is waiting for.
  final _downloads = <String, _Download>{};

  /// Downloads not yet over, cancelled ones still cleaning up included:
  /// their `.part` files are not pruned.
  final _live = <_Download>{};
  final _queue = Queue<_Download>();
  var _running = 0;
  var _serial = 0;

  /// Catalog fetches under way, by path.
  final _refreshes = <String, Future<String>>{};
  Future<Directory>? _ready;

  /// The folder, created and excluded from backup once per launch: iOS can
  /// drop the flag when it restores the app.
  Future<Directory> _folder() async {
    final ready = _ready ??= _prepare();
    try {
      return await ready;
    } catch (_) {
      _ready = null;
      rethrow;
    }
  }

  Future<Directory> _prepare() async {
    final support = await getApplicationSupportDirectory();
    final folder = Directory('${support.path}/$_folderName');
    await folder.create(recursive: true);
    final excluded = await _exclusion.exclude(folder.path);
    if (excluded.failureOrNull case final failure?) {
      Log.e('remote_assets', 'Not excluded from backup: $failure');
    }
    return folder;
  }

  @override
  Future<Result<String>> catalog(String path) => guard(() async {
    final folder = await _folder();
    final kept = File(
      '${folder.path}/$_catalogPrefix${Uri.encodeComponent(path)}',
    );
    if (!await kept.exists()) return _refresh(path, kept);
    final text = await kept.readAsString();
    unawaited(
      _refresh(path, kept).then<void>(
        (_) {},
        onError: (Object error) =>
            Log.d('remote_assets', 'Catalog $path not refreshed: $error'),
      ),
    );
    return text;
  }, mapper: _mapStorageError);

  /// Fetches the catalog at [path] and keeps it as [kept]; calls during
  /// one fetch share it.
  Future<String> _refresh(String path, File kept) {
    final running = _refreshes[path];
    if (running != null) return running;
    final fetch = _fetch(path, kept);
    _refreshes[path] = fetch;
    fetch.whenComplete(() {
      if (_refreshes[path] == fetch) _refreshes.remove(path);
    }).ignore();
    return fetch;
  }

  Future<String> _fetch(String path, File kept) async {
    final text = await _files.text(path);
    final part = File('${kept.path}.part');
    await part.writeAsString(text, flush: true);
    await part.rename(kept.path);
    return text;
  }

  @override
  Future<Result<String?>> localPath(RemoteAsset asset) => guard(() async {
    final file = File('${(await _folder()).path}/${asset.fileName}');
    return await file.exists() ? file.path : null;
  });

  @override
  Stream<AssetProgress> ensure(List<RemoteAsset> assets) {
    final wanted = {for (final a in assets) a.sha256: a}.values.toList();
    final present = <RemoteAsset>[];
    final joined = <_Download>[];
    var left = false;
    late final StreamController<AssetProgress> out;

    void emit() {
      if (left || out.isClosed) return;
      var bytesDone = 0;
      var filesDone = present.length;
      for (final asset in present) {
        bytesDone += asset.bytes;
      }
      for (final download in joined) {
        if (download.placed) {
          bytesDone += download.asset.bytes;
          filesDone++;
        } else {
          bytesDone += download.received.clamp(0, download.asset.bytes);
        }
      }
      out.add(
        AssetProgress(
          bytesDone: bytesDone,
          bytesTotal: wanted.fold(0, (sum, a) => sum + a.bytes),
          filesDone: filesDone,
          filesTotal: wanted.length,
        ),
      );
    }

    Future<void> run() async {
      try {
        final folder = await _folder();
        final missing = <RemoteAsset>[];
        for (final asset in wanted) {
          final there = await File('${folder.path}/${asset.fileName}').exists();
          (there ? present : missing).add(asset);
        }
        if (left) return;
        for (final asset in missing) {
          final download = _downloads[asset.sha256] ??= _start(asset, folder);
          download.joined++;
          download.listeners.add(emit);
          joined.add(download);
        }
        _pump();
        emit();
        Failure? failure;
        for (final download in joined) {
          try {
            await download.done.future;
          } on Failure catch (error) {
            failure ??= error;
          }
        }
        if (left) return;
        if (failure != null) out.addError(failure);
      } catch (error, stack) {
        if (!left) out.addError(_failure(error, stack), stack);
      }
      if (!left) await out.close();
    }

    out = StreamController<AssetProgress>(
      onListen: run,
      onCancel: () async {
        left = true;
        for (final download in joined) {
          download.listeners.remove(emit);
        }
        await Future.wait(joined.map(_leave));
      },
    );
    return out.stream;
  }

  @override
  Future<Result<void>> prune(Set<RemoteAsset> keep) => guard(() async {
    final folder = await _folder();
    final names = {
      for (final asset in keep) asset.fileName,
      for (final download in _live) download.partName,
    };
    await for (final entry in folder.list()) {
      final name = entry.uri.pathSegments.lastWhere((s) => s.isNotEmpty);
      if (!names.contains(name) && !name.startsWith(_catalogPrefix)) {
        await entry.delete(recursive: true);
      }
    }
  });

  _Download _start(RemoteAsset asset, Directory folder) {
    final download = _Download(
      asset,
      folder: folder,
      partName: '${asset.fileName}.${_serial++}.part',
    );
    _live.add(download);
    _queue.add(download);
    return download;
  }

  void _pump() {
    while (_running < _concurrency && _queue.isNotEmpty) {
      final download = _queue.removeFirst();
      _running++;
      download.run = _run(download).whenComplete(() {
        _running--;
        _live.remove(download);
        _pump();
      });
    }
  }

  /// Never throws: the outcome goes to [_Download.done].
  Future<void> _run(_Download download) async {
    final asset = download.asset;
    final part = File('${download.folder.path}/${download.partName}');
    try {
      final received = Completer<void>();
      download.stop = received;
      download.subscription = _files
          .download(asset.path, part)
          .listen(
            (bytes) {
              download.received = bytes;
              download.notify();
            },
            onError: (Object error, StackTrace stack) {
              if (!received.isCompleted) received.completeError(error, stack);
            },
            onDone: () {
              if (!received.isCompleted) received.complete();
            },
            cancelOnError: true,
          );
      await received.future;
      if (download.cancelled) return;
      final digest = await sha256.bind(part.openRead()).first;
      if ('$digest' != asset.sha256) {
        throw ValidationFailure(
          'Asset ${asset.path}: SHA-256 $digest, not ${asset.sha256}',
        );
      }
      await part.rename('${download.folder.path}/${asset.fileName}');
      download.placed = true;
      download.done.complete();
      download.notify();
    } catch (error, stack) {
      if (!download.cancelled) {
        download.done.completeError(_failure(error, stack), stack);
      }
    } finally {
      if (_downloads[asset.sha256] == download) {
        _downloads.remove(asset.sha256);
      }
      if (await part.exists()) await part.delete();
    }
  }

  /// One call stops waiting for [download]; the last one stops it.
  Future<void> _leave(_Download download) async {
    if (--download.joined > 0 || download.done.isCompleted) return;
    download.cancelled = true;
    if (_downloads[download.asset.sha256] == download) {
      _downloads.remove(download.asset.sha256);
    }
    if (_queue.remove(download)) {
      _live.remove(download);
      return;
    }
    await download.subscription?.cancel();
    final stop = download.stop;
    if (stop != null && !stop.isCompleted) stop.complete();
    await download.run;
  }

  static Failure _failure(Object error, StackTrace stack) {
    if (error is Failure) return error;
    final failure = _mapStorageError(error) ?? UnknownFailure('$error', error);
    Log.e('remote_assets', failure.message, error, stack);
    return failure;
  }

  /// Cloud Storage's own codes, then [mapFirebaseError].
  static Failure? _mapStorageError(Object error) => switch (error) {
    FirebaseException(code: 'object-not-found') => NotFoundFailure(
      error.message ?? error.code,
      error,
    ),
    FirebaseException(code: 'unauthorized' || 'unauthenticated') =>
      PermissionFailure(error.message ?? error.code, error),
    FirebaseException(code: 'retry-limit-exceeded') => NetworkFailure(
      error.message ?? error.code,
      error,
    ),
    _ => mapFirebaseError(error),
  };
}

/// One file's download, shared by every call that wants it.
class _Download {
  _Download(this.asset, {required this.folder, required this.partName}) {
    // Its failure reaches the calls waiting; with none left, it is dropped.
    done.future.ignore();
  }

  final RemoteAsset asset;
  final Directory folder;

  /// Unique, so a cancelled download still cleaning up never shares its
  /// file with a new one of the same asset.
  final String partName;

  final done = Completer<void>();
  final listeners = <void Function()>{};
  var joined = 0;
  var received = 0;
  var placed = false;
  var cancelled = false;
  StreamSubscription<int>? subscription;
  Completer<void>? stop;
  Future<void>? run;

  void notify() {
    for (final listener in [...listeners]) {
      listener();
    }
  }
}
