/// One system alarm, at a time or a time with a wake window, that rings
/// through silent mode and Focus with the phone locked and the app closed.
/// iOS 26 (AlarmKit) only for now; Android (an alarm-clock alarm with a
/// full-screen intent) comes in a later pass. Elsewhere [SystemAlarm]
/// answers [AlarmAuthorization.unsupported] and throws
/// [AlarmError.unsupported].
///
/// - [SystemAlarm]: authorization; [SystemAlarm.schedule] at the set time,
///   the fallback that rings whatever happens to the app;
///   [SystemAlarm.ringNow] for smart wake, which leaves the alarm set for
///   its time when it fails; [SystemAlarm.cancel]; the [AlarmStatus]
///   (scheduled, alerting, snoozed, stopped; when it rang, how many
///   snoozes) by [SystemAlarm.status] and [SystemAlarm.changes].
/// - Stop and snooze are the system alert's buttons; the snooze length and
///   every text and the tint come from the app ([AlarmLook]). Snoozing is
///   AlarmKit's countdown: it rings again after the snooze.
/// - The status is kept natively, so a stop or snooze while the app was
///   not running is caught up at the next launch; when it was not seen, it
///   rang at the time it was due.
/// - When to ring early is the app's call (forge_sleep's `smartWakeNow`).
///
/// ## App setup (iOS 26, Swift Package Manager)
///
/// - `Info.plist`: `NSAlarmKitUsageDescription`, the reason for alarms
///   (without it, or empty, nothing is scheduled), and
///   `NSSupportsLiveActivities` true.
/// - A widget extension (iOS 26), embedded in the Runner: AlarmKit expects
///   one for the snooze countdown and may otherwise dismiss the alarm. Its
///   only source is a copy of this package's
///   `extension/AlarmLiveActivity.swift` (the Live Activity while snoozed;
///   its look is the app's), which declares `ForgeAlarmMetadata` exactly
///   as the plugin does: the two are matched by name. Its `Info.plist`
///   has `NSExtension` › `NSExtensionPointIdentifier`
///   `com.apple.widgetkit-extension` and `NSSupportsLiveActivities` true;
///   no entitlements or App Group.
/// - No App Intents: AlarmKit runs stop and snooze itself.
library;

export 'src/system_alarm.dart';
