/// Pushed messages over FCM topics, one per language, shown in front of the
/// app through forge_notifications, the install's push token, and a record
/// of the user's devices with it.
///
/// Register `MessagingModule` after the app's `NotificationTaps` and
/// `Notifications`, and call `TopicRepository.follow` once the device allows
/// notifications, again on resume until it gives true (iOS has no push
/// token before APNs gives one) and after a failure. `DevicesModule` goes
/// after `AuthModule` and needs forge_device's `DeviceModule`.
///
/// ## App setup (firebase_messaging 17)
///
/// Push tokens stay off until the first follow. Android,
/// `android/app/src/main/AndroidManifest.xml`, in `<application>` (the
/// channel is `MessagingModule.channel`, which `LocalNotifications` creates
/// at init as its `channel` or one of its `otherChannels`, so a message in
/// the background finds it; the icon is its `androidIcon`):
/// ```xml
/// <meta-data android:name="firebase_messaging_auto_init_enabled"
///   android:value="false"/>
/// <meta-data
///   android:name="com.google.firebase.messaging.default_notification_channel_id"
///   android:value="<channel id>"/>
/// <meta-data
///   android:name="com.google.firebase.messaging.default_notification_icon"
///   android:resource="@drawable/<androidIcon>"/>
/// ```
/// iOS, `Info.plist`: `FirebaseMessagingAutoInitEnabled` false; the Push
/// Notifications capability (`aps-environment`), `remote-notification` in
/// the background modes, and an APNs key uploaded to the Firebase project.
library;

export 'src/devices_module.dart';
export 'src/domain/device.dart';
export 'src/domain/device_repository.dart';
export 'src/domain/devices_usecases.dart';
export 'src/domain/language_topics.dart';
export 'src/domain/push_token_source.dart';
export 'src/domain/topic_repository.dart';
export 'src/messaging_module.dart';
export 'src/presentation/device_session.dart';
