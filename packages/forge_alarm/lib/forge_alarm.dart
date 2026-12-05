/// One alarm, at a time or a time with a wake window, that the app's own
/// process rings: the app's tone, looped, rising from near silence to full
/// volume, and a time-sensitive notification with Snooze and Stop. iOS
/// only for now; elsewhere [InAppAlarm] answers
/// [AlarmNotifications.unsupported] and throws [AlarmError.unsupported].
///
/// - [InAppAlarm]: the notifications permission; [InAppAlarm.schedule] at
///   the set time; [InAppAlarm.ringNow] for smart wake;
///   [InAppAlarm.snooze]; [InAppAlarm.cancel]; the [AlarmStatus]
///   (scheduled, alerting, snoozed, stopped; when it rang, how many
///   snoozes, whether it may snooze, when it rings again, its snooze) by
///   [InAppAlarm.status] and [InAppAlarm.changes].
/// - The texts ([AlarmLook]) and the tone ([AlarmTone]) come from the app.
/// - It rings only while the app's process lives: in the background
///   something must keep it running, such as a recording audio session
///   during a measured night. A native wall-clock timer rings it, so the
///   Flutter engine need not run. A process that starts after the alarm
///   came due, or while it rang, finds it [AlarmState.stopped]; nothing
///   rang meanwhile, which [AlarmStatus.rangAt] tells.
/// - The tone plays through the app's audio session as it stands when that
///   is `playAndRecord` (with `defaultToSpeaker`, or it plays at the
///   earpiece) or `playback`, so a recording goes on; otherwise it sets
///   `playback` while it rings. Both sound through the silent switch. The
///   media volume is the ceiling of the ramp.
/// - The notification plays no sound: the tone is the app's. Snooze works
///   on a locked phone; Stop opens the app, which sees
///   [AlarmState.stopped]. With the app open the notification goes only to
///   the list, as the app's own screen rings. When the app is not allowed
///   notifications the alarm still rings, without them.
///
/// ## App setup (iOS)
///
/// - The tone is an asset in the app's pubspec, in a format
///   `AVAudioPlayer` reads; PCM (WAV, CAF) loops without a gap.
/// - The Runner's entitlements: `com.apple.developer.usernotifications.time-sensitive`
///   true, so the notification passes Focus.
/// - The app delegate makes itself the notification center's delegate, so
///   Flutter forwards the actions to this plugin:
///
///   ```swift
///   UNUserNotificationCenter.current().delegate = self
///   ```
///
///   in `application(_:didFinishLaunchingWithOptions:)`, before `super`.
library;

export 'src/in_app_alarm.dart';
