import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forge_core/forge_core.dart';
import 'package:forge_remote_model/forge_remote_model.dart';

/// Serves [files] by path; a path it does not have fails.
class _Files implements ModelFiles {
  final files = <String, List<int>>{};
  final asked = <String>[];

  @override
  Future<void> download(String path, File to) async {
    asked.add(path);
    final bytes = files[path];
    if (bytes == null) throw const NetworkFailure();
    await to.writeAsBytes(bytes);
  }
}

ModelRelease _release(String id, List<int> bytes, {String? hash}) =>
    ModelRelease(
      id: id,
      path: 'models/$id.mlmodel',
      sha256: hash ?? '${sha256.convert(bytes)}',
    );

void main() {
  late Directory root;
  late Directory folder;
  late _Files files;
  late CachedRemoteModelRepository repository;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('remote_model');
    folder = Directory('${root.path}/sounds');
    files = _Files();
    repository = CachedRemoteModelRepository(files, folder: () async => folder);
  });

  tearDown(() => root.delete(recursive: true));

  Future<String> read(RemoteModel? model) => File(model!.path).readAsString();

  test('nothing kept: the app uses its own model', () async {
    expect((await repository.current()).valueOrNull, isNull);
  });

  test('a release is downloaded, checked and kept', () async {
    files.files['models/a.mlmodel'] = 'model a'.codeUnits;
    final updated = await repository.update(_release('a', 'model a'.codeUnits));
    expect(updated.valueOrNull?.id, 'a');
    expect(updated.valueOrNull?.path, endsWith('/sounds/a.mlmodel'));
    expect(await read(updated.valueOrNull), 'model a');
    expect((await repository.current()).valueOrNull, updated.valueOrNull);
  });

  test('the kept release is not downloaded again', () async {
    files.files['models/a.mlmodel'] = 'model a'.codeUnits;
    final release = _release('a', 'model a'.codeUnits);
    await repository.update(release);
    await repository.update(release);
    expect(files.asked, ['models/a.mlmodel']);
  });

  test('a new release replaces the kept one and its file', () async {
    files.files['models/a.mlmodel'] = 'model a'.codeUnits;
    files.files['models/b.mlmodel'] = 'model b'.codeUnits;
    await repository.update(_release('a', 'model a'.codeUnits));
    final b = await repository.update(_release('b', 'model b'.codeUnits));
    expect(b.valueOrNull?.id, 'b');
    expect(await read(b.valueOrNull), 'model b');
    expect(folder.listSync().map((e) => e.uri.pathSegments.last).toSet(), {
      '.model.json',
      'b.mlmodel',
    });
  });

  test('a file that does not match its SHA-256 is not kept', () async {
    files.files['models/a.mlmodel'] = 'model a'.codeUnits;
    files.files['models/b.mlmodel'] = 'tampered'.codeUnits;
    final a = (await repository.update(_release('a', 'model a'.codeUnits)))
        .valueOrNull;
    final b = await repository.update(_release('b', 'model b'.codeUnits));
    expect(b.failureOrNull, isA<ValidationFailure>());
    expect((await repository.current()).valueOrNull, a);
    expect(File('${folder.path}/b.mlmodel').existsSync(), isFalse);
    expect(File('${folder.path}/b.mlmodel.part').existsSync(), isFalse);
  });

  test('a failed download keeps the model kept before', () async {
    files.files['models/a.mlmodel'] = 'model a'.codeUnits;
    final a = (await repository.update(_release('a', 'model a'.codeUnits)))
        .valueOrNull;
    final b = await repository.update(_release('b', 'model b'.codeUnits));
    expect(b.isOk, isFalse);
    expect((await repository.current()).valueOrNull, a);
  });

  test('no release deletes the kept model', () async {
    files.files['models/a.mlmodel'] = 'model a'.codeUnits;
    await repository.update(_release('a', 'model a'.codeUnits));
    expect((await repository.update(null)).valueOrNull, isNull);
    expect((await repository.current()).valueOrNull, isNull);
    expect(folder.existsSync(), isFalse);
  });

  test('a kept model whose file is gone is none', () async {
    files.files['models/a.mlmodel'] = 'model a'.codeUnits;
    final a = await repository.update(_release('a', 'model a'.codeUnits));
    await File(a.valueOrNull!.path).delete();
    expect((await repository.current()).valueOrNull, isNull);
  });
}
