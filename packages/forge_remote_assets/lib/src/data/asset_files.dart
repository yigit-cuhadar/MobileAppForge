import 'dart:convert';
import 'dart:io';

import 'package:firebase_storage/firebase_storage.dart';

/// Where remote assets and their catalogs are read from. Throws.
abstract interface class AssetFiles {
  /// The file at [path], as UTF-8 text.
  Future<String> text(String path);

  /// Writes the file at [path] to [to], emitting the bytes written so far;
  /// done once it is whole. Cancelling the subscription stops the download.
  Stream<int> download(String path, File to);
}

/// [AssetFiles] in the project's default Cloud Storage bucket.
class StorageAssetFiles implements AssetFiles {
  const StorageAssetFiles(this._storage);

  final FirebaseStorage _storage;

  @override
  Future<String> text(String path) async {
    final data = await _storage.ref(path).getData();
    if (data == null) throw StateError('No data at $path');
    return utf8.decode(data);
  }

  @override
  Stream<int> download(String path, File to) async* {
    final task = _storage.ref(path).writeToFile(to);
    var running = true;
    try {
      await for (final snapshot in task.snapshotEvents) {
        yield snapshot.bytesTransferred;
      }
      running = false;
    } on Object {
      running = false;
      rethrow;
    } finally {
      // Still running here only when the listener cancelled.
      if (running) await task.cancel();
    }
  }
}
