/// One alarm, at a time or a time with a wake window, that the app's own
/// process rings: the app's tone, looped, rising from near silence to full
/// volume, and a notification with Snooze and Stop. iOS and Android;
/// elsewhere [InAppAlarm] answers [AlarmNotifications.unsupported] and
/// throws [AlarmError.unsupported].
///
/// - [InAppAlarm]: the notifications permission; [InAppAlarm.schedule] at
///   the set time; [InAppAlarm.ringNow] for smart wake;
///   [InAppAlarm.snooze]; [InAppAlarm.cancel]; the [AlarmStatus]
///   (scheduled, alerting, snoozed, stopped; when it rang, how many
///   snoozes, whether it may snooze, when it rings again, its snooze and
///   snooze deadline) by
///   [InAppAlarm.status] and [InAppAlarm.changes].
/// - The texts ([AlarmLook]) and the tone ([AlarmTone]) come from the app.
/// - Smart wake is the app's: it keeps [AlarmStatus.window] and calls
///   [InAppAlarm.ringNow] at the moment it picks.
///
/// ## iOS
///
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
///   silent switch. The tone is tried again, at the volume it had reached,
///   when the interruption ends, on a route change, every few seconds and
///   shortly after the app becomes active (a Stop or Snooze that opened
///   it comes first); once it plays the notification is made silent again.
///   A tone said to play whose position stands still counts as stopped.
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
///
/// ## Android (14 and later)
///
/// - Each ring (the set time, the end of a snooze, [InAppAlarm.ringNow]) is
///   an alarm clock of the system (`AlarmManager.setAlarmClock`): exact,
///   shown in the status bar, and it wakes the device and starts the app's
///   process when that is not running, so the alarm rings without anything
///   keeping the app alive. It does not survive a reboot or a force stop,
///   as on iOS nothing rings once the process is gone; the next start
///   finds it as iOS does: one ringing when its process ended is stopped
///   and keeps [AlarmStatus.rangAt], and a ring more than two minutes late
///   does not sound and ends [AlarmState.stopped].
/// - It rings from a foreground service of type `systemExempted`: the tone,
///   copied from the app's asset when scheduled, loops on the alarm stream
///   with the same rise. The alarm volume is its ceiling; it sounds in
///   silent mode and, as alarms do, through Do Not Disturb. A tone that
///   stops is started again within seconds, from the ramp's start; one
///   that cannot play gives way to the system's alarm sound. Any format
///   `MediaPlayer` reads.
/// - The service's notification, in a silent high-importance channel named
///   by [AlarmLook.channel], has the look's small icon and title, Snooze while the alarm
///   may snooze (on a locked phone too) and Stop, which stops it and opens
///   the app's launcher activity, unlocking first. Its full-screen intent
///   opens that activity over the lock screen with the screen on; while
///   the phone is in use it shows as a heads-up notification instead, also
///   over the app's own ringing screen. While the alarm rings the plugin
///   shows the activity over the lock screen; when the ring ends except by
///   a snooze it asks the phone to unlock, so the app follows a Stop.
/// - Notifications map to `POST_NOTIFICATIONS`: [AlarmNotifications.notDetermined]
///   until [InAppAlarm.requestNotifications] asked (from the app's
///   activity). Refused, the alarm still rings, without the notification
///   and its full-screen screen.
///
/// ## App setup (Android)
///
/// - `minSdk` 34.
/// - `USE_EXACT_ALARM` in the app's manifest: the alarm clocks need it, and
///   so does the `systemExempted` service. Play grants it only to alarm
///   clock apps, declared in the Play Console, as it does
///   `USE_FULL_SCREEN_INTENT`, which the package declares with
///   `POST_NOTIFICATIONS`, `FOREGROUND_SERVICE`,
///   `FOREGROUND_SERVICE_SYSTEM_EXEMPTED`, `WAKE_LOCK`, its service and its
///   receiver. Without the full-screen permission the notification still
///   shows and the tone rings.
/// - The small icon [AlarmLook.androidIcon]: a white-on-transparent
///   drawable at `res/drawable/<androidIcon>.xml` (or `.png`), kept from
///   resource shrinking by `res/raw/keep.xml`:
///   `<resources xmlns:tools="http://schemas.android.com/tools" tools:keep="@drawable/<androidIcon>"/>`.
///   [InAppAlarm.schedule] fails without it.
/// - The launcher activity is the ringing screen's: `launchMode`
///   `singleTop`, as Flutter's template sets it, so Stop reaches the
///   running activity. The app routes to its ringing screen on
///   [AlarmState.alerting], as on iOS.
library;

export 'src/in_app_alarm.dart';
