import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:forge_core/forge_core.dart';
import 'package:forge_firebase/forge_firebase.dart';

import '../domain/remote_model.dart';
import '../domain/remote_model_repository.dart';
import 'model_files.dart';

/// Keeps the model in the folder [_folder] gives (the app's, one per
/// model), beside `.model.json`, which names it once its file is checked.
/// Nothing else is kept there.
class CachedRemoteModelRepository implements RemoteModelRepository {
  const CachedRemoteModelRepository(this._files, {required this._folder});

  final ModelFiles _files;
  final Future<Directory> Function() _folder;

  // Ids start with a letter or digit, so no model's file takes its name.
  static const _manifest = '.model.json';

  @override
  Future<Result<RemoteModel?>> current() =>
      guard(() async => _kept(await _folder()));

  @override
  Future<Result<RemoteModel?>> update(ModelRelease? release) => guard(() async {
    final folder = await _folder();
    if (release == null) {
      if (await folder.exists()) await folder.delete(recursive: true);
      return null;
    }
    final kept = await _kept(folder);
    if (kept?.id == release.id) return kept;
    await folder.create(recursive: true);
    final file = File('${folder.path}/${release.fileName}');
    final part = File('${file.path}.part');
    try {
      await _files.download(release.path, part);
      final digest = await sha256.bind(part.openRead()).first;
      if ('$digest' != release.sha256) {
        throw ValidationFailure(
          'Model ${release.id}: SHA-256 $digest, not ${release.sha256}',
        );
      }
      await part.rename(file.path);
    } finally {
      if (await part.exists()) await part.delete();
    }
    // Named only once whole: a kill before leaves the old one named.
    final manifest = File('${folder.path}/$_manifest.part');
    await manifest.writeAsString(
      jsonEncode({'id': release.id, 'file': release.fileName}),
      flush: true,
    );
    await manifest.rename('${folder.path}/$_manifest');
    await for (final entry in folder.list()) {
      final name = entry.uri.pathSegments.lastWhere((s) => s.isNotEmpty);
      if (name != _manifest && name != release.fileName) {
        await entry.delete(recursive: true);
      }
    }
    return RemoteModel(id: release.id, path: file.path);
  }, mapper: mapFirebaseError);

  /// The model `.model.json` names, if its file is there.
  static Future<RemoteModel?> _kept(Directory folder) async {
    final manifest = File('${folder.path}/$_manifest');
    if (!await manifest.exists()) return null;
    final json = jsonDecode(await manifest.readAsString()) as Map;
    final model = RemoteModel(
      id: json['id'] as String,
      path: '${folder.path}/${json['file']}',
    );
    return await File(model.path).exists() ? model : null;
  }
}
