import 'package:forge_core/forge_core.dart';
import 'package:get_it/get_it.dart';
import 'package:path_provider/path_provider.dart';

import 'data/background_downloader_engine.dart';
import 'data/background_model_store.dart';
import 'data/fake_model_store.dart';
import 'domain/model_store.dart';

/// Registers [ModelStore], then `initialize()` it once at startup.
/// `.fake()` registers the [FakeModelStore] too, which tests control.
class ModelStoreModule implements FeatureModule {
  const ModelStoreModule() : _fake = false;
  const ModelStoreModule.fake() : _fake = true;

  final bool _fake;

  @override
  void register(GetIt sl) {
    if (_fake) {
      sl
        ..registerLazySingleton(FakeModelStore.new)
        ..registerLazySingleton<ModelStore>(() => sl<FakeModelStore>());
    } else {
      sl.registerLazySingleton<ModelStore>(
        () => BackgroundModelStore(
          engine: BackgroundDownloaderEngine(),
          supportDirectory: getApplicationSupportDirectory,
        ),
      );
    }
  }
}
