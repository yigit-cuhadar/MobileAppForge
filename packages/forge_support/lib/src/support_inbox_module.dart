import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:forge_core/forge_core.dart';
import 'package:get_it/get_it.dart';

import 'data/firestore_support_inbox_repository.dart';
import 'domain/support_inbox_repository.dart';
import 'domain/support_inbox_usecases.dart';
import 'presentation/new_thread_count_cubit.dart';
import 'presentation/support_inbox_cubit.dart';
import 'presentation/support_thread_cubit.dart';

/// Registers an admin panel's support inbox over the users' [feedback]
/// collections, with replies through the callable [replyFunction] in
/// [functionsRegion], and the count of New threads.
class SupportInboxModule implements FeatureModule {
  const SupportInboxModule({
    required this.feedback,
    required this.replyFunction,
    required this.functionsRegion,
  });

  /// The id of the users' feedback collections, such as `feedback`.
  final String feedback;
  final String replyFunction;
  final String functionsRegion;

  @override
  void register(GetIt sl) {
    sl
      ..registerLazySingleton<SupportInboxRepository>(
        () => FirestoreSupportInboxRepository(
          FirebaseFirestore.instance,
          FirebaseFunctions.instanceFor(region: functionsRegion),
          function: replyFunction,
          feedback: feedback,
        ),
      )
      ..registerFactory(() => WatchThreads(sl()))
      ..registerFactory(() => WatchNewThreadCount(sl()))
      ..registerFactory(() => WatchReplies(sl()))
      ..registerFactory(() => CloseThread(sl()))
      ..registerFactory(() => ReopenThread(sl()))
      ..registerFactory(() => SendReply(sl()))
      ..registerFactory(
        () => SupportInboxCubit(
          watchThreads: sl(),
          closeThread: sl(),
          reopenThread: sl(),
        ),
      )
      ..registerFactoryParam<SupportThreadCubit, String, void>(
        (threadPath, _) => SupportThreadCubit(
          threadPath: threadPath,
          watchReplies: sl(),
          sendReply: sl(),
        ),
      )
      ..registerFactory(() => NewThreadCountCubit(watchNewThreadCount: sl()));
  }
}
