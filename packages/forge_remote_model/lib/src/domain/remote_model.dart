import 'dart:convert';

import 'package:forge_core/forge_core.dart';

/// A model released for download, as its Remote Config value says:
/// `{"id":"sounds-2","path":"models/sounds-2.mlmodel","sha256":"…"}`.
class ModelRelease extends Equatable {
  const ModelRelease({
    required this.id,
    required this.path,
    required this.sha256,
  });

  /// The release in a Remote Config [value]; null for an empty one (no
  /// release: the app's own model). Throws [FormatException] for anything
  /// else that is not a release.
  static ModelRelease? parse(String value) {
    if (value.trim().isEmpty) return null;
    final json = jsonDecode(value);
    if (json is! Map ||
        json['id'] is! String ||
        json['path'] is! String ||
        json['sha256'] is! String) {
      throw FormatException('Not a model release', value);
    }
    final release = ModelRelease(
      id: json['id'] as String,
      path: json['path'] as String,
      sha256: (json['sha256'] as String).toLowerCase(),
    );
    if (!_safeId.hasMatch(release.id)) {
      throw FormatException('Not a model id', release.id);
    }
    if (!_hex.hasMatch(release.sha256)) {
      throw FormatException('Not a SHA-256', release.sha256);
    }
    return release;
  }

  static final _safeId = RegExp(r'^[A-Za-z0-9][A-Za-z0-9._-]*$');
  static final _hex = RegExp(r'^[0-9a-f]{64}$');

  /// Unique per model; it names the file on the device.
  final String id;

  /// The file's path in the project's default Storage bucket.
  final String path;

  /// The file's SHA-256, lowercase hex.
  final String sha256;

  /// The file's name on the device: the id with the path's extension,
  /// which some runtimes read (Core ML compiles only `.mlmodel`).
  String get fileName {
    final name = path.split('/').last;
    final dot = name.lastIndexOf('.');
    return dot <= 0 ? id : '$id${name.substring(dot)}';
  }

  @override
  List<Object?> get props => [id, path, sha256];
}

/// A downloaded model on the device, checked against its release.
class RemoteModel extends Equatable {
  const RemoteModel({required this.id, required this.path});

  final String id;

  /// The file's absolute path.
  final String path;

  @override
  List<Object?> get props => [id, path];
}
