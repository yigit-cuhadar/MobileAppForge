import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:forge_core/forge_core.dart';
import 'package:get_it/get_it.dart';

import 'announcements_setup.dart';
import 'data/callable_admin_announcement_repository.dart';
import 'domain/admin_announcement_repository.dart';
import 'domain/announcement_admin_usecases.dart';
import 'presentation/announcements_cubit.dart';

/// Registers the panel's announcements page as [setup] says. Needs the
/// access module's `CheckAdminAccess`.
class AnnouncementAdminModule implements FeatureModule {
  const AnnouncementAdminModule(this.setup);

  final AnnouncementsSetup setup;

  @override
  void register(GetIt sl) {
    sl
      ..registerSingleton(setup)
      ..registerLazySingleton<AdminAnnouncementRepository>(
        () => CallableAdminAnnouncementRepository(
          FirebaseFunctions.instanceFor(region: setup.functionsRegion),
          FirebaseFirestore.instance,
          sendFunction: setup.sendFunction,
          cancelFunction: setup.cancelFunction,
        ),
      )
      ..registerFactory(() => WatchAnnouncements(sl()))
      ..registerFactory(() => SendAnnouncement(sl(), setup.languages))
      ..registerFactory(() => SendTestAnnouncement(sl(), setup.languages))
      ..registerFactory(() => CancelAnnouncement(sl()))
      ..registerFactory(
        () => AnnouncementsCubit(
          watchAnnouncements: sl(),
          sendAnnouncement: sl(),
          sendTestAnnouncement: sl(),
          cancelAnnouncement: sl(),
          checkAdminAccess: sl(),
          languages: setup.languages,
        ),
      );
  }
}
