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
///   snoozes, whether it may snooze, when it rings again, its snooze and
///   snooze deadline) by
///   [InAppAlarm.status] and [InAppAlarm.changes].
/// - The texts ([AlarmLook]) and the tone ([AlarmTone]) come from the app.
/// - It rings only while the app's process lives: in the background
///   something must keep it running, such as a recording audio session
///   during a measured night. A native wall-clock timer rings it, so the
///   Flutter engine need not run. It never rings more than two minutes
///   late: a process that starts, or a timer that fires (the process was
///   suspended), later than that finds it [AlarmState.stopped] without
///   ringing; [AlarmStatus.rangAt] stays as it was. One ringing when its process ended is stopped too, and keeps its
///   [AlarmStatus.rangAt].
/// - The tone plays through the app's audio session as it stands when that
///   is `playAndRecord` or `playback`, so a recording goes on; a
///   `playAndRecord` session that plays at the earpiece is sent to the
///   speaker while it rings. Otherwise it sets `playback` while it rings
///   and then gives back the session it found, also when a night started
///   during the ring held the session meanwhile. Both sound through the
///   silent switch. The media volume is the ceiling of the ramp.
/// - The notification plays no sound while the tone plays. When the tone
///   does not start, or anything stops it (a call, another app, a route
///   change, the session set back), the notification sounds instead, once: the tone itself when it is a notification sound
///   (PCM, IMA4, µ-law or a-law in WAV, CAF or AIFF, under 30 seconds),
///   otherwise the default sound, at the ringer's volume and muted by the
///   silent switch. The tone is tried again, from the ramp's start, when
///   the interruption ends, on a route change, every few seconds and
///   shortly after the app becomes active (a Stop or Snooze that opened
///   it comes first); once it plays the notification is made silent again.
/// - Snooze works on a locked phone, until the snooze limit or the snooze
///   deadline; past either the notification offers Stop only, also when
///   the deadline passes while it rings, and a Snooze tapped late is
///   refused: the alarm rings on. Stop opens the app, which sees
///   [AlarmState.stopped]. With the app open the notification goes only to
///   the list, as the app's own screen rings, with its sound when it has
///   one. When the app is not allowed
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
