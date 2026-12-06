import 'package:forge_core/forge_core.dart';
import 'package:get_it/get_it.dart';

import 'device_locator.dart';
import 'locator.dart';

/// Registers [Locator] as the [DeviceLocator].
class SunModule implements FeatureModule {
  const SunModule();

  @override
  void register(GetIt sl) =>
      sl.registerLazySingleton<Locator>(() => const DeviceLocator());
}
