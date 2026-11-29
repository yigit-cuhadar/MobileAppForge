import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:forge_core/forge_core.dart';
import 'package:forge_device/forge_device.dart';
import 'package:get_it/get_it.dart';

import 'data/firestore_feedback_repository.dart';
import 'domain/feedback_repository.dart';
import 'domain/feedback_usecases.dart';
import 'presentation/feedback_cubit.dart';

/// Registers the feedback form, whose messages go to [feedback], and
/// [onSent] after each one. Needs `AuthModule` for the current user and
/// forge_device's [DeviceDetailsSource] (`DeviceModule`).
class FeedbackFormModule implements FeatureModule {
  const FeedbackFormModule({required this.feedback, required this.onSent});

  /// The path of user `uid`'s feedback collection, such as
  /// `users/{uid}/feedback`; the support inbox reads its id as a group.
  final String Function(String uid) feedback;
  final void Function() onSent;

  @override
  void register(GetIt sl) {
    sl
      ..registerLazySingleton<FeedbackRepository>(
        () => FirestoreFeedbackRepository(
          FirebaseFirestore.instance,
          sl(),
          feedback: feedback,
        ),
      )
      ..registerFactory(() => SendFeedback(sl()))
      ..registerFactoryParam<FeedbackCubit, String, void>(
        (source, _) => FeedbackCubit(
          sendFeedback: sl(),
          getCurrentUser: sl(),
          source: source,
          onSent: onSent,
        ),
      );
  }
}
