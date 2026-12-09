import 'dart:async';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forge_core/forge_core.dart';
import 'package:forge_device/forge_device.dart';
import 'package:forge_remote_assets/forge_remote_assets.dart';
import 'package:mocktail/mocktail.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

class _Exclusion extends Mock implements BackupExclusion {}

class _Paths extends PathProviderPlatform with MockPlatformInterfaceMixin {
  _Paths(this.support);

  final String support;

  @override
  Future<String?> getApplicationSupportPath() async => support;
}

/// Serves [files] and [texts] by path; a path it does not have fails. A
/// download writes half its file, then waits for its path's gate, if any;
/// a text waits for [textGate], if any.
class _Files implements AssetFiles {
  final files = <String, List<int>>{};
  final texts = <String, String>{};
  final asked = <String>[];
  final cancelled = <String>[];
  final gates = <String, StreamController<void>>{};
  final started = StreamController<String>.broadcast();
  var running = 0;
  var mostRunning = 0;
  var textsAsked = 0;
  Completer<String>? textGate;

  /// Holds [path]'s downloads, after their first half, until [open].
  void close(String path) => gates[path] = StreamController.broadcast();

  void open(String path) => gates.remove(path)!.add(null);

  @override
  Future<String> text(String path) async {
    textsAsked++;
    return await textGate?.future ??
        texts[path] ??
        (throw const NetworkFailure());
  }

  @override
  Stream<int> download(String path, File to) async* {
    asked.add(path);
    running++;
    if (running > mostRunning) mostRunning = running;
    var finished = false;
    try {
      final bytes = files[path];
      if (bytes == null) throw const NetworkFailure();
      final half = bytes.length ~/ 2;
      await to.writeAsBytes(bytes.sublist(0, half));
      started.add(path);
      yield half;
      final gate = gates[path];
      // yield*, so a cancel reaches the wait at once, as with Storage.
      if (gate != null) yield* gate.stream.take(1).map((_) => half);
      // Appended, as a real download goes on: a part deleted meanwhile
      // ends up without its first half.
      await to.writeAsBytes(bytes.sublist(half), mode: FileMode.append);
      yield bytes.length;
      finished = true;
    } finally {
      running--;
      if (!finished && files.containsKey(path)) cancelled.add(path);
    }
  }
}

RemoteAsset _asset(String name, {String? content, String? hash}) {
  final bytes = (content ?? 'sound $name').codeUnits;
  return RemoteAsset(
    path: 'sounds/$name.ogg',
    bytes: bytes.length,
    sha256: hash ?? '${sha256.convert(bytes)}',
  );
}

void main() {
  late Directory root;
  late Directory folder;
  late _Files files;
  late _Exclusion exclusion;
  late CachedRemoteAssetRepository repository;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('remote_assets');
    folder = Directory('${root.path}/sounds');
    PathProviderPlatform.instance = _Paths(root.path);
    files = _Files();
    exclusion = _Exclusion();
    when(() => exclusion.exclude(any()))
        .thenAnswer((_) async => const Ok(null));
    repository = CachedRemoteAssetRepository(
      files,
      exclusion,
      folder: 'sounds',
    );
  });

  tearDown(() => root.delete(recursive: true));

  void serve(String name, [String? content]) =>
      files.files['sounds/$name.ogg'] = (content ?? 'sound $name').codeUnits;

  Set<String> folderNames() => folder.existsSync()
      ? folder.listSync().map((e) => e.uri.pathSegments.last).toSet()
      : {};

  Future<String?> local(RemoteAsset asset) async =>
      (await repository.localPath(asset)).valueOrNull;

  group('ensure', () {
    test('downloads, checks and keeps the files, with progress', () async {
      serve('a');
      serve('b');
      final a = _asset('a');
      final b = _asset('b');
      expect(await local(a), isNull);

      final progress = await repository.ensure([a, b, a]).toList();
      expect(
        progress.last,
        AssetProgress(
          bytesDone: a.bytes + b.bytes,
          bytesTotal: a.bytes + b.bytes,
          filesDone: 2,
          filesTotal: 2,
        ),
      );
      expect(progress.first.filesDone, 0);
      expect(await File((await local(a))!).readAsString(), 'sound a');
      expect(await local(b), endsWith('/sounds/${b.fileName}'));
      expect(folderNames(), {a.fileName, b.fileName});
    });

    test('files on the device are not downloaded again', () async {
      serve('a');
      final a = _asset('a');
      await repository.ensure([a]).drain<void>();
      final progress = await repository.ensure([a]).toList();
      expect(files.asked, ['sounds/a.ogg']);
      expect(progress, [
        AssetProgress(
          bytesDone: a.bytes,
          bytesTotal: a.bytes,
          filesDone: 1,
          filesTotal: 1,
        ),
      ]);
    });

    test('a file that does not match its SHA-256 is not kept', () async {
      serve('a', 'tampered');
      final a = _asset('a');
      await expectLater(
        repository.ensure([a]),
        emitsThrough(emitsError(isA<ValidationFailure>())),
      );
      expect(await local(a), isNull);
      expect(folderNames(), isEmpty);
    });

    test(
      'a failed file lets the others land; a retry fetches only it',
      () async {
        serve('a');
        final a = _asset('a');
        final b = _asset('b');
        await expectLater(
          repository.ensure([a, b]),
          emitsThrough(emitsError(isA<NetworkFailure>())),
        );
        expect(await local(a), isNotNull);
        expect(await local(b), isNull);

        serve('b');
        files.asked.clear();
        await repository.ensure([a, b]).drain<void>();
        expect(files.asked, ['sounds/b.ogg']);
        expect(await local(b), isNotNull);
      },
    );

    test('a file already downloading is joined, not fetched twice', () async {
      serve('a');
      serve('b');
      files.close('sounds/a.ogg');
      final a = _asset('a');
      final b = _asset('b');
      final first = repository.ensure([a]).toList();
      await files.started.stream.first;
      final second = repository.ensure([a, b]).toList();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      files.open('sounds/a.ogg');
      expect((await first).last.filesDone, 1);
      expect((await second).last.filesDone, 2);
      expect(files.asked, ['sounds/a.ogg', 'sounds/b.ogg']);
    });

    test('cancelling stops the download and leaves no file', () async {
      serve('a');
      files.close('sounds/a.ogg');
      final a = _asset('a');
      final subscription = repository.ensure([a]).listen(null);
      await files.started.stream.first;
      await subscription.cancel();
      expect(files.cancelled, ['sounds/a.ogg']);
      expect(files.running, 0);
      expect(await local(a), isNull);
      expect(folderNames(), isEmpty);
    });

    test('a download another call still waits for goes on', () async {
      serve('a');
      files.close('sounds/a.ogg');
      final a = _asset('a');
      final leaving = repository.ensure([a]).listen(null);
      final staying = repository.ensure([a]).toList();
      await files.started.stream.first;
      await leaving.cancel();
      files.open('sounds/a.ogg');
      expect((await staying).last.filesDone, 1);
      expect(files.cancelled, isEmpty);
      expect(await local(a), isNotNull);
    });

    test('downloads a few files at a time', () async {
      const names = ['a', 'b', 'c', 'd', 'e'];
      names.forEach(serve);
      final assets = names.map(_asset).toList();
      await repository.ensure(assets).drain<void>();
      expect(files.asked, hasLength(5));
      expect(files.mostRunning, 3);
    });
  });

  group('races', () {
    /// Fills the three download slots with b, c and d, held.
    Future<Future<List<AssetProgress>>> fillSlots() async {
      for (final name in ['b', 'c', 'd']) {
        serve(name);
        files.close('sounds/$name.ogg');
      }
      final starts = files.started.stream.take(3).toList();
      final busy = repository.ensure(['b', 'c', 'd'].map(_asset).toList());
      final progress = busy.toList();
      await starts;
      return progress;
    }

    void openSlots() {
      for (final name in ['b', 'c', 'd']) {
        files.open('sounds/$name.ogg');
      }
    }

    test('the limit holds across overlapping calls', () async {
      final busy = await fillSlots();
      serve('e');
      serve('f');
      final more = repository.ensure([_asset('e'), _asset('f')]).toList();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(files.running, 3);
      openSlots();
      await busy;
      expect((await more).last.filesDone, 2);
      expect(files.mostRunning, 3);
    });

    test('cancelling a queued download never fetches it', () async {
      final busy = await fillSlots();
      serve('e');
      final queued = repository.ensure([_asset('e')]).listen(null);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      await queued.cancel();
      openSlots();
      await busy;
      expect(files.asked, isNot(contains('sounds/e.ogg')));
      expect(await local(_asset('e')), isNull);
    });

    test('a queued file that lands meanwhile is not fetched again', () async {
      final busy = await fillSlots();
      serve('e');
      final e = _asset('e');
      final queued = repository.ensure([e]).toList();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      File('${folder.path}/${e.fileName}').writeAsStringSync('sound e');
      openSlots();
      await busy;
      expect((await queued).last.filesDone, 1);
      expect(files.asked, isNot(contains('sounds/e.ogg')));
    });

    test('prune spares a download that starts while it lists', () async {
      await repository.localPath(_asset('a'));
      for (var i = 0; i < 2000; i++) {
        File('${folder.path}/stray$i').writeAsStringSync('');
      }
      serve('a');
      files.close('sounds/a.ogg');
      final a = _asset('a');
      final pruning = repository.prune({});
      final progress = repository.ensure([a]).toList();
      await pruning;
      files.open('sounds/a.ogg');
      expect((await progress).last.filesDone, 1);
      expect(await local(a), isNotNull);
      expect(folderNames(), {a.fileName});
    });

    test('a part that cannot be deleted does not break a cancel', () async {
      serve('a');
      files.close('sounds/a.ogg');
      final subscription = repository.ensure([_asset('a')]).listen(null);
      await files.started.stream.first;
      await Process.run('chmod', ['555', folder.path]);
      addTearDown(() => Process.run('chmod', ['755', folder.path]));
      await subscription.cancel();
      expect(files.cancelled, ['sounds/a.ogg']);
    });
  });

  test(
    'parts left by a kill are deleted when the folder is first used',
    () async {
      folder.createSync(recursive: true);
      final kept = _asset('a').fileName;
      for (final name in ['$kept.0.part', '.catalog.x.part', kept]) {
        File('${folder.path}/$name').writeAsStringSync('');
      }
      await repository.localPath(_asset('a'));
      expect(folderNames(), {kept});
    },
  );

  test('one hash under two extensions lands as two files', () async {
    final hash = '${sha256.convert('same'.codeUnits)}';
    final ogg = RemoteAsset(path: 'sounds/x.ogg', bytes: 4, sha256: hash);
    final mp3 = RemoteAsset(path: 'sounds/x.mp3', bytes: 4, sha256: hash);
    files.files[ogg.path] = 'same'.codeUnits;
    files.files[mp3.path] = 'same'.codeUnits;
    final progress = await repository.ensure([ogg, mp3]).toList();
    expect(progress.last.filesDone, 2);
    expect(await local(ogg), isNotNull);
    expect(await local(mp3), isNotNull);
  });

  group('catalog', () {
    const path = 'sounds/catalog.json';

    File keptCopy() => File('${folder.path}/.catalog.sounds%2Fcatalog.json');

    /// Waits for the background refresh to land [text] in the kept copy.
    Future<void> landed(String text) async {
      for (var i = 0; i < 100; i++) {
        if (keptCopy().existsSync() && keptCopy().readAsStringSync() == text) {
          return;
        }
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      fail('The kept catalog never became $text');
    }

    test('with no copy kept, is fetched and kept', () async {
      files.texts[path] = '{"version":1}';
      expect((await repository.catalog(path)).valueOrNull, '{"version":1}');
      expect(keptCopy().readAsStringSync(), '{"version":1}');
    });

    test('fails with neither a fetch nor a kept copy', () async {
      expect(
        (await repository.catalog(path)).failureOrNull,
        isA<NetworkFailure>(),
      );
    });

    test(
      'the kept copy comes at once; the next call gets the refresh',
      () async {
        files.texts[path] = '{"version":1}';
        await repository.catalog(path);
        files.texts[path] = '{"version":2}';
        final gate = files.textGate = Completer<String>();

        expect((await repository.catalog(path)).valueOrNull, '{"version":1}');
        expect((await repository.catalog(path)).valueOrNull, '{"version":1}');
        expect(files.textsAsked, 2, reason: 'one refresh, shared');

        files.textGate = null;
        gate.complete('{"version":2}');
        await landed('{"version":2}');
        expect((await repository.catalog(path)).valueOrNull, '{"version":2}');
      },
    );

    test('a failed refresh keeps the kept copy', () async {
      files.texts[path] = '{"version":1}';
      await repository.catalog(path);
      files.texts.remove(path);
      expect((await repository.catalog(path)).valueOrNull, '{"version":1}');
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect((await repository.catalog(path)).valueOrNull, '{"version":1}');
      expect(files.textsAsked, 3, reason: 'a new refresh after the failure');
    });
  });

  test('the folder is excluded from backup once', () async {
    files.texts['sounds/catalog.json'] = '{}';
    await repository.catalog('sounds/catalog.json');
    expect(await local(_asset('a')), isNull);
    expect(folder.existsSync(), isTrue);
    verify(() => exclusion.exclude(folder.path)).called(1);
  });

  test('a failed exclusion does not stop the files', () async {
    when(() => exclusion.exclude(any()))
        .thenAnswer((_) async => const Err(UnknownFailure()));
    serve('a');
    await repository.ensure([_asset('a')]).drain<void>();
    expect(await local(_asset('a')), isNotNull);
  });

  test('prune deletes the files not kept, and keeps the catalog', () async {
    serve('a');
    serve('b');
    files.texts['sounds/catalog.json'] = '{}';
    final a = _asset('a');
    final b = _asset('b');
    await repository.catalog('sounds/catalog.json');
    await repository.ensure([a, b]).drain<void>();
    File('${folder.path}/stray.ogg.7.part').writeAsStringSync('half');

    expect((await repository.prune({a})).isOk, isTrue);
    expect(await local(a), isNotNull);
    expect(await local(b), isNull);
    expect(folderNames(), {a.fileName, '.catalog.sounds%2Fcatalog.json'});
  });
}
