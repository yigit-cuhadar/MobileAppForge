import AlarmKit
import AppIntents

/// The alert's Stop button. It stops the alarm and brings the app to the
/// front, which learns of the stop through the alarm's status. It runs in
/// the app's process, so the app registers this package's intents
/// ([ForgeAlarmIntents]).
public struct StopAlarmIntent: LiveActivityIntent {
  public static let title: LocalizedStringResource = "Stop alarm"
  public static let supportedModes: IntentModes = .foreground
  public static let isDiscoverable = false

  @Parameter(title: "Alarm")
  public var alarmID: String

  public init() {}

  init(alarmID: UUID) {
    self.alarmID = alarmID.uuidString
  }

  @MainActor
  public func perform() async throws -> some IntentResult {
    if let id = UUID(uuidString: alarmID) { SystemAlarm.shared.stopFromAlert(id: id) }
    return .result()
  }
}

/// This package's App Intents, for the app's own `AppIntentsPackage` to
/// include: without it the system cannot find [StopAlarmIntent].
public struct ForgeAlarmIntents: AppIntentsPackage {}
