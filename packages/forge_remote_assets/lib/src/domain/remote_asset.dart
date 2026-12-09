import 'package:forge_core/forge_core.dart';

/// A file in Cloud Storage as a catalog names it:
/// `{"path":"sounds/rain/rain_1.3f9a2c.ogg","bytes":48213,"sha256":"…"}`.
/// A path holds one content for good; a new content gets a new path.
class RemoteAsset extends Equatable {
  /// Throws [FormatException] for a path that is not safe and relative, a
  /// negative size or a hash that is not SHA-256 hex; the hash is kept in
  /// lowercase.
  factory RemoteAsset({
    required String path,
    required int bytes,
    required String sha256,
  }) {
    final hash = sha256.toLowerCase();
    if (!_safePath.hasMatch(path)) {
      throw FormatException('Not a relative path', path);
    }
    if (bytes < 0) throw FormatException('Not a size', bytes);
    if (!_hex.hasMatch(hash)) throw FormatException('Not a SHA-256', sha256);
    return RemoteAsset._(path, bytes, hash);
  }

  const RemoteAsset._(this.path, this.bytes, this.sha256);

  /// The asset a catalog entry [json] describes. Throws [FormatException]
  /// for anything else.
  factory RemoteAsset.fromJson(Object? json) {
    if (json is! Map ||
        json['path'] is! String ||
        json['bytes'] is! int ||
        json['sha256'] is! String) {
      throw FormatException('Not a remote asset', json);
    }
    return RemoteAsset(
      path: json['path'] as String,
      bytes: json['bytes'] as int,
      sha256: json['sha256'] as String,
    );
  }

  // Segments start with a letter or digit: no `..`, no hidden names.
  static final _safePath = RegExp(
    r'^[A-Za-z0-9][A-Za-z0-9._-]*(/[A-Za-z0-9][A-Za-z0-9._-]*)*$',
  );
  static final _hex = RegExp(r'^[0-9a-f]{64}$');

  /// The file's path in the project's default Storage bucket.
  final String path;

  /// The file's size.
  final int bytes;

  /// The file's SHA-256, lowercase hex.
  final String sha256;

  /// The file's name on the device: its hash with the path's extension,
  /// which players read to tell the format.
  String get fileName {
    final name = path.split('/').last;
    final dot = name.lastIndexOf('.');
    return dot <= 0 ? sha256 : '$sha256${name.substring(dot)}';
  }

  @override
  List<Object?> get props => [path, bytes, sha256];
}

/// How far an `ensure` is: files on the device count whole, files
/// downloading by the bytes received so far.
class AssetProgress extends Equatable {
  const AssetProgress({
    required this.bytesDone,
    required this.bytesTotal,
    required this.filesDone,
    required this.filesTotal,
  });

  final int bytesDone;
  final int bytesTotal;
  final int filesDone;
  final int filesTotal;

  @override
  List<Object?> get props => [bytesDone, bytesTotal, filesDone, filesTotal];
}
