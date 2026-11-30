import 'package:cloud_functions/cloud_functions.dart';
import 'package:forge_core/forge_core.dart';
import 'package:get_it/get_it.dart';

import 'app_settings_setup.dart';
import 'data/callable_app_settings_repository.dart';
import 'domain/app_settings_repository.dart';
import 'domain/app_settings_usecases.dart';
import 'presentation/app_settings_cubit.dart';

/// Registers the panel's App settings page as [setup] says. Needs the
/// access module's `CheckAdminAccess`.
class AppSettingsAdminModule implements FeatureModule {
  const AppSettingsAdminModule(this.setup);

  final AppSettingsSetup setup;

  @override
  void register(GetIt sl) {
    sl
      ..registerSingleton(setup)
      ..registerLazySingleton<AppSettingsRepository>(
        () => CallableAppSettingsRepository(
          FirebaseFunctions.instanceFor(region: setup.functionsRegion),
          getFunction: setup.getFunction,
          publishFunction: setup.publishFunction,
          historyFunction: setup.historyFunction,
        ),
      )
      ..registerFactory(() => LoadAppSettings(sl()))
      ..registerFactory(() => LoadSettingsHistory(sl()))
      ..registerFactory(() => PublishAppSettings(sl(), setup.specs))
      ..registerFactory(
        () => AppSettingsCubit(
          loadAppSettings: sl(),
          loadSettingsHistory: sl(),
          publishAppSettings: sl(),
          checkAdminAccess: sl(),
          specs: setup.specs,
        ),
      );
  }
}
