import 'package:device_info_plus/device_info_plus.dart';
import 'package:forge_core/forge_core.dart';
import 'package:get_it/get_it.dart';

import 'backup_exclusion.dart';
import 'device_details.dart';
import 'platform_device_details.dart';

/// Registers [DeviceDetailsSource] over the platform plugins, and
/// [BackupExclusion].
class DeviceModule implements FeatureModule {
  const DeviceModule();

  @override
  void register(GetIt sl) => sl
    ..registerLazySingleton<DeviceDetailsSource>(
      () => PlatformDeviceDetails(DeviceInfoPlugin()),
    )
    ..registerLazySingleton(() => const BackupExclusion());
}
