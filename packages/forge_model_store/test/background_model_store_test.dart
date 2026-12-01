import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:forge_core/forge_core.dart';
import 'package:forge_model_store/forge_model_store.dart';
import 'package:forge_model_store/src/data/background_model_store.dart';
import 'package:forge_model_store/src/data/download_engine.dart';

import 'support/fake_download_engine.dart';
import 'support/fixtures.dart';

int _stampOf(FakeDownloadEngine e) =>
    int.parse(e.enqueued.last.taskId.split(':').last);

void main() {
  late Directory support;
  late FakeDownloadEngine engine;
  late BackgroundModelStore store;
  late List<Map<String, ModelState>> states;

  BackgroundModelStore newStore() => BackgroundModelStore(
    engine: engine,
    supportDirectory: () async => support,
  );

  ModelState stateOf(String id) => states.last.of(id);

  /// Lets the unawaited verification and cleanup finish.
  // Stores a test restarted; settle waits for theirs too.
  final restarted = <BackgroundModelStore>[];

  /// Lets callbacks run, then waits while any store is still hashing: the
  /// hash runs in an isolate, which is slow on CI.
  Future<void> settle() async {
    await Future<void>.delayed(const Duration(milliseconds: 50));
    for (var i = 0; i < 200; i++) {
      var verifying = false;
      for (final s in [store, ...restarted]) {
        final now = await s.watch().first;
        verifying |= now.values.any((state) => state is Verifying);
      }
      if (!verifying) return;
      await Future<void>.delayed(const Duration(milliseconds: 25));
    }
  }

  void writeFile(String id, String name, String content) {
    Directory('${support.path}/models/$id').createSync(recursive: true);
    File('${support.path}/models/$id/$name').writeAsStringSync(content);
  }

  bool exists(String id) =>
      Directory('${support.path}/models/$id').existsSync();

  setUp(() async {
    restarted.clear();
    support = await Directory.systemTemp.createTemp('forge_models');
    engine = FakeDownloadEngine();
    store = newStore();
    await store.initialize();
    states = [];
    store.watch().listen(states.add);
  });

  // An index write a test did not wait for may still be renaming its file.
  tearDown(() async {
    for (var attempt = 0; ; attempt++) {
      try {
        return await support.delete(recursive: true);
      } on FileSystemException {
        if (attempt == 20) rethrow;
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
    }
  });

  group('download', () {
    test('queues the model file in its folder', () async {
      final entry = entryOf('m');

      expect((await store.download(entry)).isOk, isTrue);

      final job = engine.enqueued.single;
      expect(job.taskId, startsWith('m:model:'));
      expect(job.url, entry.file.url);
      expect(job.directory, 'models/m');
      expect(job.filename, 'model.gguf');
      expect(ModelEntry.tryFromJson(jsonDecode(job.metaData)), entry);
      expect(stateOf('m'), const Downloading(0, 1000));
    });

    test('queues the projector too, and counts both in the progress', () async {
      await store.download(entryOf('m', projector: 'mm'));

      expect(engine.enqueued.map((j) => FakeDownloadEngine.kindOf(j.taskId)), [
        'm:model',
        'm:projector',
      ]);
      expect(engine.job('m:projector').filename, 'projector.gguf');
      engine.progress('m:model', 0.5);
      expect(stateOf('m'), const Downloading(500, 1500));
      engine.progress('m:projector', 1);
      expect(stateOf('m'), const Downloading(1000, 1500));
    });

    test('fails and cleans up when the task cannot be queued', () async {
      engine.canEnqueue = false;

      final result = await store.download(entryOf('m'));

      expect(result.failureOrNull, isA<UnknownFailure>());
      expect(stateOf('m'), isA<Failed>());
      expect(exists('m'), isFalse);
    });

    test('does nothing while it is already downloading', () async {
      await store.download(entryOf('m'));
      await store.download(entryOf('m'));

      expect(engine.enqueued, hasLength(1));
    });

    test('a failed download starts over', () async {
      final entry = entryOf('m');
      await store.download(entry);
      engine.status('m:model', DownloadStatus.failed);
      await settle();
      expect(stateOf('m'), isA<Failed>());

      await store.download(entry);

      expect(stateOf('m'), const Downloading(0, 1000));
      expect(engine.enqueued, hasLength(2));
    });
  });

  group('state from updates', () {
    test('a failed task fails the model, drops its files and tasks', () async {
      await store.download(entryOf('m', projector: 'mm'));
      writeFile('m', 'model.gguf', 'partial');

      engine.status('m:projector', DownloadStatus.failed);
      await settle();

      expect(stateOf('m'), isA<Failed>());
      expect(exists('m'), isFalse);
      expect(engine.cancelled, containsAll(['m:model', 'm:projector']));
    });

    test('late updates of a cancelled download do not bring it back', () async {
      await store.download(entryOf('m'));
      final late = engine.job('m:model');

      await store.cancel('m');
      engine.emit(
        DownloadUpdate(
          taskId: late.taskId,
          metaData: late.metaData,
          status: DownloadStatus.running,
          progress: 0.3,
        ),
      );

      expect(stateOf('m'), const NotInstalled());
      expect(engine.cancelled, ['m:model']);
    });

    test('progress after a pause keeps it paused', () async {
      await store.download(entryOf('m'));
      engine.progress('m:model', 0.4);
      expect((await store.pause('m')).isOk, isTrue);
      expect(stateOf('m'), const Paused(400, 1000));

      engine.progress('m:model', 0.45);

      expect(stateOf('m'), const Paused(400, 1000));
    });
  });

  group('pause and resume', () {
    test('pause fails when the server cannot resume', () async {
      await store.download(entryOf('m'));
      engine.pausable = false;

      final result = await store.pause('m');

      expect(result.failureOrNull, isA<ValidationFailure>());
      expect(stateOf('m'), isA<Downloading>());
      expect(engine.paused, isEmpty);
    });

    test('pause pauses nothing when one of two files cannot resume', () async {
      await store.download(entryOf('m', projector: 'mm'));
      engine.pausable = false;
      engine.status('m:projector', DownloadStatus.complete);

      // The finished file is not asked; the other one cannot pause.
      expect((await store.pause('m')).isOk, isFalse);
      expect(engine.paused, isEmpty);
    });

    test('resume and pause on nothing fail', () async {
      expect((await store.resume('m')).failureOrNull, isA<ValidationFailure>());
      expect((await store.pause('m')).failureOrNull, isA<ValidationFailure>());
    });

    test('a restarted task moves a paused download to downloading', () async {
      await store.download(entryOf('m'));
      engine.progress('m:model', 0.4);
      await store.pause('m');

      engine.status('m:model', DownloadStatus.paused);
      expect(stateOf('m'), const Paused(400, 1000));
      engine.status('m:model', DownloadStatus.running);

      expect(stateOf('m'), const Downloading(400, 1000));
    });

    test('resume continues the paused task', () async {
      await store.download(entryOf('m'));
      engine.progress('m:model', 0.4);
      await store.pause('m');

      await store.resume('m');

      expect(stateOf('m'), const Downloading(400, 1000));
      expect(engine.enqueued, hasLength(1));
    });

    test('resume starts the file over when nothing can be resumed', () async {
      await store.download(entryOf('m'));
      engine.progress('m:model', 0.4);
      await store.pause('m');
      engine.canResume = false;

      await store.resume('m');

      expect(stateOf('m'), const Downloading(0, 1000));
      expect(engine.enqueued, hasLength(2));
    });

    test('download resumes a paused model', () async {
      final entry = entryOf('m');
      await store.download(entry);
      await store.pause('m');

      await store.download(entry);

      expect(stateOf('m'), isA<Downloading>());
      expect(engine.enqueued, hasLength(1));
    });
  });

  group('verification', () {
    Future<void> downloaded(ModelEntry entry, Map<String, String> files) async {
      await store.download(entry);
      for (final e in files.entries) {
        writeFile(entry.id, e.key, e.value);
      }
      for (final job in List.of(engine.enqueued)) {
        engine.status(
          FakeDownloadEngine.kindOf(job.taskId),
          DownloadStatus.complete,
        );
      }
      await settle();
    }

    test('installs a model whose files match', () async {
      final entry = entryOf('m', projector: 'mm');
      await downloaded(entry, {
        'model.gguf': 'weights',
        'projector.gguf': 'mm',
      });

      expect(
        stateOf('m'),
        Installed(
          '${support.path}/models/m/model.gguf',
          1500,
          projectorPath: '${support.path}/models/m/projector.gguf',
        ),
      );
      expect(store.pathOf('m'), '${support.path}/models/m/model.gguf');
      expect(states.map((m) => m.of('m')), contains(const Verifying()));
      expect(engine.forgotten, containsAll(['m:model', 'm:projector']));
    });

    test('waits for every file before verifying', () async {
      await store.download(entryOf('m', projector: 'mm'));
      writeFile('m', 'model.gguf', 'weights');

      engine.status('m:model', DownloadStatus.complete);
      await settle();

      expect(stateOf('m'), isA<Downloading>());
    });

    test('deletes the files and fails on a wrong checksum', () async {
      await downloaded(entryOf('m'), {'model.gguf': 'tampered'});

      final state = stateOf('m');
      expect(state, isA<Failed>());
      expect((state as Failed).failure, isA<ChecksumFailure>());
      expect(exists('m'), isFalse);
      expect(store.pathOf('m'), isNull);
    });

    test('fails when the file is missing', () async {
      await downloaded(entryOf('m'), {});

      expect(stateOf('m'), isA<Failed>());
    });

    test('remembers installed models across launches', () async {
      await downloaded(entryOf('m'), {'model.gguf': 'weights'});

      final next = newStore();
      await next.initialize();

      expect(next.pathOf('m'), '${support.path}/models/m/model.gguf');
      expect(await next.watch().first, {
        'm': Installed('${support.path}/models/m/model.gguf', 1000),
      });
    });

    test('forgets a model whose files are gone', () async {
      await downloaded(entryOf('m'), {'model.gguf': 'weights'});
      File('${support.path}/models/m/model.gguf').deleteSync();

      final next = newStore();
      await next.initialize();

      expect(next.pathOf('m'), isNull);
      expect(await next.watch().first, isEmpty);
    });
  });

  group('after a restart', () {
    DownloadUpdate record(
      ModelEntry entry,
      String kind,
      DownloadStatus status, {
      double? progress,
      int stamp = 5,
    }) => DownloadUpdate(
      taskId: '${entry.id}:$kind:$stamp',
      metaData: jsonEncode(entry.toJson()),
      status: status,
      progress: progress,
    );

    Future<BackgroundModelStore> restart(List<DownloadUpdate> records) async {
      engine = FakeDownloadEngine()..leftovers = records;
      final next = newStore();
      restarted.add(next);
      await next.initialize();
      return next;
    }

    test('a paused download comes back with its progress', () async {
      final entry = entryOf('m');
      await store.download(entry);
      engine.progress('m:model', 0.25);
      await store.pause('m');
      await settle();

      // The plugin reports no progress for a paused task.
      final next = await restart([
        record(entry, 'model', DownloadStatus.paused, stamp: _stampOf(engine)),
      ]);

      expect(await next.watch().first, {'m': const Paused(250, 1000)});
    });

    test(
      'a download that completed while the app was dead is verified',
      () async {
        final entry = entryOf('m');
        writeFile('m', 'model.gguf', 'weights');

        final next = await restart([
          record(entry, 'model', DownloadStatus.complete, progress: 1),
        ]);
        await settle();

        expect(next.pathOf('m'), '${support.path}/models/m/model.gguf');
        expect(engine.forgotten, ['m:model']);
      },
    );

    test(
      'two files, one complete: verifies when the other completes',
      () async {
        final entry = entryOf('m', projector: 'mm');
        writeFile('m', 'model.gguf', 'weights');
        writeFile('m', 'projector.gguf', 'mm');

        final next = await restart([
          record(entry, 'model', DownloadStatus.complete, progress: 1),
          record(entry, 'projector', DownloadStatus.running, progress: 0.9),
        ]);
        await settle();
        expect(await next.watch().first, {'m': const Downloading(1450, 1500)});

        engine.emit(record(entry, 'projector', DownloadStatus.complete));
        await settle();

        expect(next.pathOf('m'), isNotNull);
      },
    );

    test('keeps only the newest attempt of a model', () async {
      final entry = entryOf('m');

      final next = await restart([
        record(entry, 'model', DownloadStatus.running, stamp: 1, progress: 0.9),
        record(entry, 'model', DownloadStatus.running, stamp: 2, progress: 0.1),
      ]);

      expect(await next.watch().first, {'m': const Downloading(100, 1000)});
      expect(engine.cancelled, ['m:model']);
    });

    test('forgets a leftover record of an installed model', () async {
      final entry = entryOf('m');
      await store.download(entry);
      writeFile('m', 'model.gguf', 'weights');
      engine.status('m:model', DownloadStatus.complete);
      await settle();

      final next = await restart([
        record(entry, 'model', DownloadStatus.complete, progress: 1),
      ]);

      expect(next.pathOf('m'), isNotNull);
      expect(engine.forgotten, ['m:model']);
    });

    test('deletes folders that are neither installed nor active', () async {
      writeFile('orphan', 'model.gguf', 'junk');
      writeFile('keep', 'model.gguf', 'weights');
      final entry = entryOf('keep');

      await restart([record(entry, 'model', DownloadStatus.running)]);

      expect(exists('orphan'), isFalse);
      expect(exists('keep'), isTrue);
    });

    test('ignores tasks of another package or with a broken record', () async {
      final next = await restart([
        const DownloadUpdate(taskId: 'other', metaData: '', progress: 0.5),
        const DownloadUpdate(taskId: 'x:model:1', metaData: '{nope'),
        DownloadUpdate(
          taskId: 'y:model:1',
          metaData: jsonEncode(entryOf('z').toJson()),
        ),
      ]);

      expect(await next.watch().first, isEmpty);
    });
  });

  group('attempts', () {
    test('updates of an earlier attempt do not touch a new one', () async {
      final entry = entryOf('m');
      await store.download(entry);
      final old = engine.job('m:model');
      engine.status('m:model', DownloadStatus.failed);
      await settle();
      await store.download(entry);

      engine.emit(
        DownloadUpdate(
          taskId: old.taskId,
          metaData: old.metaData,
          status: DownloadStatus.failed,
          progress: 0.9,
        ),
      );
      await settle();

      expect(stateOf('m'), const Downloading(0, 1000));
      expect(engine.enqueued[0].taskId, isNot(engine.enqueued[1].taskId));
    });
  });

  group('cancel and delete', () {
    test('cancel stops the tasks and removes the partial files', () async {
      await store.download(entryOf('m', projector: 'mm'));
      writeFile('m', 'model.gguf', 'part');

      expect((await store.cancel('m')).isOk, isTrue);

      expect(stateOf('m'), const NotInstalled());
      expect(engine.cancelled, ['m:model', 'm:projector']);
      expect(exists('m'), isFalse);
    });

    test('cancel leaves an installed model alone', () async {
      await store.download(entryOf('m'));
      writeFile('m', 'model.gguf', 'weights');
      engine.status('m:model', DownloadStatus.complete);
      await settle();

      await store.cancel('m');

      expect(stateOf('m'), isA<Installed>());
    });

    test('delete removes an installed model for good', () async {
      await store.download(entryOf('m'));
      writeFile('m', 'model.gguf', 'weights');
      engine.status('m:model', DownloadStatus.complete);
      await settle();

      await store.delete('m');

      expect(stateOf('m'), const NotInstalled());
      expect(exists('m'), isFalse);
      final next = newStore();
      await next.initialize();
      expect(next.pathOf('m'), isNull);
    });
  });

  test('usedBytes counts installed models only', () async {
    await store.download(entryOf('m'));
    expect((await store.usedBytes()).valueOrNull, 0);
    writeFile('m', 'model.gguf', 'weights');
    engine.status('m:model', DownloadStatus.complete);
    await settle();
    await store.download(entryOf('n'));

    expect((await store.usedBytes()).valueOrNull, 1000);
  });
}
