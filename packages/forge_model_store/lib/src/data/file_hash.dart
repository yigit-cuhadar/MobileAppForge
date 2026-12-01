import 'dart:io';
import 'dart:isolate';

import 'package:crypto/crypto.dart';

typedef FileHasher = Future<String> Function(String path);

/// The file's SHA-256 as lowercase hex, read as a stream in an isolate: the
/// files are gigabytes.
Future<String> sha256OfFile(String path) => Isolate.run(() async {
  final digest = await sha256.bind(File(path).openRead()).first;
  return digest.toString();
});
