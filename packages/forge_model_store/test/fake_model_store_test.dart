import 'package:flutter_test/flutter_test.dart';
import 'package:forge_core/forge_core.dart';
import 'package:forge_model_store/forge_model_store.dart';

import 'support/fixtures.dart';

void main() {
  late FakeModelStore store;
  final entry = entryOf('m');

  setUp(() => store = FakeModelStore());

  test('watch starts with the current states and follows the script', () async {
    final seen = <ModelState>[];
    final sub = store.watch().listen((m) => seen.add(m.of('m')));

    await store.download(entry);
    store.advance('m', 0.5);
    store.finish('m');
    await pumpEventQueue();
    await sub.cancel();

    expect(seen, [
      const NotInstalled(),
      const Downloading(0, 1000),
      const Downloading(500, 1000),
      const Installed('/models/m/model.gguf', 1000),
    ]);
    expect(store.pathOf('m'), '/models/m/model.gguf');
    expect((await store.usedBytes()).valueOrNull, 1000);
  });

  test('pause, resume, cancel and delete move the state', () async {
    await store.download(entry);
    await store.pause('m');
    expect(await store.watch().first, {'m': const Paused(0, 1000)});
    await store.resume('m');
    expect(await store.watch().first, {'m': const Downloading(0, 1000)});
    await store.cancel('m');
    expect(await store.watch().first, isEmpty);
    store.install(entry);
    await store.delete('m');
    expect(store.pathOf('m'), isNull);
  });

  test('downloadFailure fails download and shows as Failed', () async {
    store.downloadFailure = const NetworkFailure();

    expect((await store.download(entry)).failureOrNull, isA<NetworkFailure>());
    expect((await store.watch().first)['m'], isA<Failed>());
  });

  test('download on a paused model resumes it with its progress', () async {
    await store.download(entry);
    store.advance('m', 0.4);
    await store.pause('m');

    await store.download(entry);

    expect(await store.watch().first, {'m': const Downloading(400, 1000)});
  });

  test(
    'pause and resume on the wrong state fail, as pauseFailure does',
    () async {
      expect((await store.pause('m')).failureOrNull, isA<ValidationFailure>());
      expect((await store.resume('m')).failureOrNull, isA<ValidationFailure>());
      await store.download(entry);
      store.pauseFailure = const ValidationFailure('no ranges');

      expect((await store.pause('m')).failureOrNull, isA<ValidationFailure>());
      expect(await store.watch().first, {'m': const Downloading(0, 1000)});
    },
  );
}
