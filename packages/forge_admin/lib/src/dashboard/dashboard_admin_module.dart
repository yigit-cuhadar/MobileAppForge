import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:forge_core/forge_core.dart';
import 'package:get_it/get_it.dart';

import 'dashboard_setup.dart';
import 'data/firestore_admin_dashboard_repository.dart';
import 'domain/admin_dashboard_repository.dart';
import 'domain/dashboard_admin_usecases.dart';
import 'presentation/dashboard_cubit.dart';

/// Registers the panel's Dashboard page as [setup] says. Needs the app's
/// `AppEnv`.
class DashboardAdminModule implements FeatureModule {
  const DashboardAdminModule(this.setup);

  final DashboardSetup setup;

  @override
  void register(GetIt sl) {
    sl
      ..registerSingleton(setup)
      ..registerLazySingleton<AdminDashboardRepository>(
        () => FirestoreAdminDashboardRepository(
          FirebaseFirestore.instance,
          FirebaseFunctions.instanceFor(region: setup.functionsRegion),
          setup,
        ),
      )
      ..registerFactory(() => LoadDashboard(sl()))
      ..registerFactory(() => LoadRangeReport(sl()))
      ..registerFactory(() => RefreshDashboard(sl()))
      ..registerFactory(() => LoadBillingEvents(sl()))
      ..registerFactory(
        () => DashboardCubit(
          loadDashboard: sl(),
          loadRangeReport: sl(),
          refreshDashboard: sl(),
          loadBillingEvents: setup.billingFunction == null ? null : sl(),
        ),
      );
  }
}
