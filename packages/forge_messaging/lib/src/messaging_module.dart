import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:forge_core/forge_core.dart';
import 'package:forge_notifications/forge_notifications.dart';
import 'package:get_it/get_it.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'data/fcm_topic_repository.dart';
import 'data/fcm_push_token_source.dart';
import 'domain/language_topics.dart';
import 'domain/push_token_source.dart';
import 'domain/topic_repository.dart';

/// Registers [TopicRepository] for the app's [topics] and [PushTokenSource].
/// Messages in front of the app show as local notification
/// [notificationId] on [channel], the Android channel the manifest names
/// as FCM's default (`LocalNotifications` creates it at init); taps on
/// them add their `data.link` (unchecked: the app checks it), or
/// [tapPayload] without one, to the app's [NotificationTaps]. Needs [NotificationTaps] and an async
/// [Notifications] registered before it.
class MessagingModule implements FeatureModule {
  const MessagingModule({
    required this.topics,
    required this.notificationId,
    required this.channel,
    required this.tapPayload,
  });

  final LanguageTopics topics;
  final int notificationId;
  final NotificationChannel channel;
  final String tapPayload;

  @override
  void register(GetIt sl) {
    sl
      ..registerLazySingleton<TopicRepository>(
        () => FcmTopicRepository(
          FirebaseMessaging.instance,
          topics,
          notificationId: notificationId,
          channel: channel,
          tapPayload: tapPayload,
          onMessage: FirebaseMessaging.onMessage,
          onMessageOpenedApp: FirebaseMessaging.onMessageOpenedApp,
          notifications: sl.getAsync<Notifications>(),
          taps: sl(),
          preferences: SharedPreferencesAsync(),
        ),
      )
      ..registerLazySingleton<PushTokenSource>(
        () => FcmPushTokenSource(FirebaseMessaging.instance),
      );
  }
}
