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

/// The installed models, remembered in a JSON file. Paths are not stored:
/// the app container's path can change between launches.
class ModelIndex {
  ModelIndex(this._file);

  final File _file;

  Future<Map<String, InstalledModel>> read() async {
    if (!await _file.exists()) return {};
    try {
      final json = jsonDecode(await _file.readAsString());
      return {
        for (final e in (json as Map<String, Object?>).entries)
          e.key: InstalledModel(
            model: (e.value! as Map)['model']! as String,
            projector: (e.value! as Map)['projector'] as String?,
            bytes: (e.value! as Map)['bytes']! as int,
          ),
      };
    } on Object catch (error, stack) {
      Log.e('ModelIndex', 'Unreadable index, starting empty', error, stack);
      return {};
    }
  }

  Future<void> write(Map<String, InstalledModel> models) async {
    final tmp = File('${_file.path}.tmp');
    await tmp.writeAsString(
      jsonEncode({
        for (final e in models.entries)
          e.key: {
            'model': e.value.model,
            'projector': ?e.value.projector,
            'bytes': e.value.bytes,
          },
      }),
    );
    await tmp.rename(_file.path);
  }
}
