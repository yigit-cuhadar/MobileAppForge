import 'package:forge_core/forge_core.dart';
import 'package:get_it/get_it.dart';

import 'data/fake_health_steps.dart';
import 'data/health_data_source.dart';
import 'data/platform_health_steps.dart';
import 'domain/health_steps.dart';
import 'domain/health_usecases.dart';

/// Registers [HealthSteps] and its use cases.
class HealthModule implements FeatureModule {
  /// Reads the platform health store. With [readsSleep] the one permission
  /// request also asks for sleep and vitals.
  const HealthModule({this.readsSleep = false}) : _fake = null;

  /// Serves [fake] instead, e.g. on a simulator without health data. Its
  /// controls stay reachable through `sl<FakeHealthSteps>()`.
  const HealthModule.fake(FakeHealthSteps this._fake) : readsSleep = false;

  /// Always false for [HealthModule.fake]: the fake's own
  /// [FakeHealthSteps.readsSleep] decides.
  final bool readsSleep;
  final FakeHealthSteps? _fake;

  @override
  void register(GetIt sl) {
    final fake = _fake;
    if (fake == null) {
      sl.registerLazySingleton<HealthSteps>(
        () => PlatformHealthSteps(HealthDataSource(readsSleep: readsSleep)),
      );
    } else {
      sl
        ..registerSingleton(fake)
        ..registerSingleton<HealthSteps>(fake);
    }
    sl
      ..registerFactory(() => GetHealthAvailability(sl()))
      ..registerFactory(() => GetStepsPermission(sl()))
      ..registerFactory(() => RequestHealthPermission(sl()))
      ..registerFactory(() => GetStepsOn(sl()))
      ..registerFactory(() => GetDailySteps(sl()))
      ..registerFactory(() => GetWorkoutsPermission(sl()))
      ..registerFactory(() => GetHealthWorkouts(sl()))
      ..registerFactory(() => GetSleepPermission(sl()))
      ..registerFactory(() => GetSleepNights(sl()))
      ..registerFactory(() => GetSleepVitals(sl()))
      ..registerFactory(() => OpenHealthSettings(sl()));
  }
}
