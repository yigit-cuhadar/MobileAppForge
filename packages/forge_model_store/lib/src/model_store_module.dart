import 'package:forge_core/forge_core.dart';
import 'package:get_it/get_it.dart';
import 'package:path_provider/path_provider.dart';

import 'data/background_downloader_engine.dart';
import 'data/background_model_store.dart';
import 'domain/model_store.dart';

/// Registers [ModelStore], then `initialize()` it once at startup. App tests
/// register a `FakeModelStore` as the [ModelStore] instead.
class ModelStoreModule implements FeatureModule {
  const ModelStoreModule();

  @override
  void register(GetIt sl) {
    sl.registerLazySingleton<ModelStore>(
      () => BackgroundModelStore(
        engine: BackgroundDownloaderEngine(),
        supportDirectory: getApplicationSupportDirectory,
      ),
    );
  }
}
