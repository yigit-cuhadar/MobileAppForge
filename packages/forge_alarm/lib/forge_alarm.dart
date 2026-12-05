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
///   snoozes, whether it may snooze, when it rings again, its snooze) by
///   [SystemAlarm.status] and [SystemAlarm.changes].
/// - Stop and snooze are the system alert's buttons; the app's own ringing
///   screen has [SystemAlarm.snooze] and [SystemAlarm.cancel]. The snooze
///   length, the tint and every text come from the app ([AlarmLook]):
///   `title` (the alert's), `stop` (the stop button's, used below iOS
///   26.1), `snooze` (the snooze button's) and `snoozed` (the title while
///   snoozed).
///   Snoozing is AlarmKit's countdown: it rings again after the snooze.
/// - The status is kept natively, so a stop or snooze while the app was
///   not running is caught up at the next launch; when it was not seen, it
///   rang at the time it was due.
/// - When to ring early is the app's call (forge_sleep's `smartWakeNow`).
///   [SystemAlarm.ringNow] runs only while the app's process is alive: in
///   the background something must keep it running, such as the app's own
///   audio session during a measured night.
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
/// - The extension target has Debug, Profile and Release configurations,
///   each based on the Runner's matching xcconfig (`Flutter/Debug.xcconfig`
///   or `Flutter/Release.xcconfig`), so `FLUTTER_BUILD_NAME` and
///   `FLUTTER_BUILD_NUMBER` give it the app's version and build number
///   (`MARKETING_VERSION` and `CURRENT_PROJECT_VERSION` set from them).
/// - In the Runner's build phases, "Embed Foundation Extensions" comes
///   before Flutter's "Thin Binary" script phase, or the build can cycle.
/// - Adding the target with the `xcodeproj` gem links an SDK-versioned
///   `Foundation.framework` into it: remove that file reference and build
///   file.
/// - The alert's Stop is an App Intent of this package (`StopAlarmIntent`):
///   it stops the alarm and brings the app to the front, where the status
///   turns [AlarmState.stopped]. The Runner registers the package's
///   intents with one Swift file (untried on a device):
///
///   ```swift
///   import AppIntents
///   import forge_alarm
///
///   struct RunnerIntents: AppIntentsPackage {
///     static var includedPackages: [any AppIntentsPackage.Type] {
///       [ForgeAlarmIntents.self]
///     }
///   }
///   ```
library;

export 'src/system_alarm.dart';
