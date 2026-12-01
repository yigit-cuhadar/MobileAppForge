import 'dart:convert';
import 'dart:io';

import 'package:forge_core/forge_core.dart';

/// What an installed model consists of, by file name inside its folder.
class InstalledModel extends Equatable {
  const InstalledModel({
    required this.model,
    required this.bytes,
    this.projector,
  });

  final String model;
  final String? projector;

  /// Of all files.
  final int bytes;

  @override
  List<Object?> get props => [model, projector, bytes];
}

typedef StoredModels = ({
  Map<String, InstalledModel> installed,
  Map<String, double> paused,
});

const StoredModels _empty = (installed: {}, paused: {});

/// What the store remembers between launches, in a JSON file: the installed
/// models, and how far each paused task got (the plugin does not keep that).
/// Paths are not stored: the app container's path can change between
/// launches.
class ModelIndex {
  ModelIndex(this._file);

  final File _file;
  Future<void> _writes = Future.value();

  Future<StoredModels> read() async {
    if (!await _file.exists()) return _empty;
    try {
      final json = jsonDecode(await _file.readAsString()) as Map;
      return (
        installed: {
          for (final e in (json['installed'] as Map).entries)
            e.key as String: InstalledModel(
              model: (e.value as Map)['model'] as String,
              projector: (e.value as Map)['projector'] as String?,
              bytes: (e.value as Map)['bytes'] as int,
            ),
        },
        paused: {
          for (final e in (json['paused'] as Map).entries)
            e.key as String: (e.value as num).toDouble(),
        },
      );
    } on Object catch (error, stack) {
      Log.e('ModelIndex', 'Unreadable index, starting empty', error, stack);
      return _empty;
    }
  }

  /// Writes happen one after another, in call order; the file is replaced
  /// whole, never half written.
  Future<void> write(
    Map<String, InstalledModel> installed,
    Map<String, double> paused,
  ) {
    final content = jsonEncode({
      'installed': {
        for (final e in installed.entries)
          e.key: {
            'model': e.value.model,
            'projector': ?e.value.projector,
            'bytes': e.value.bytes,
          },
      },
      'paused': paused,
    });
    final write = _writes.catchError((Object _) {}).then((_) async {
      final tmp = File('${_file.path}.tmp');
      await tmp.writeAsString(content, flush: true);
      await tmp.rename(_file.path);
    });
    _writes = write;
    return write;
  }
}
