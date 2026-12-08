import 'dart:io';

import 'package:firebase_storage/firebase_storage.dart';

/// Where released model files are downloaded from. Throws.
abstract interface class ModelFiles {
  /// Writes the file at [path] to [to], replacing it.
  Future<void> download(String path, File to);
}

/// [ModelFiles] in the project's default Cloud Storage bucket.
class StorageModelFiles implements ModelFiles {
  const StorageModelFiles(this._storage);

  final FirebaseStorage _storage;

  @override
  Future<void> download(String path, File to) =>
      _storage.ref(path).writeToFile(to);
}
