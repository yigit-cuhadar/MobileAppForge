import AlarmCore
import AlarmKit
import Foundation
import SwiftUI

/// The metadata type of every alarm this plugin schedules. It is shared
/// with the app's widget extension by name: the extension cannot link this
/// plugin, so it declares the same type, exactly as follows, and its Live
/// Activity is `ActivityConfiguration(for: AlarmAttributes<ForgeAlarmMetadata>.self)`:
///
/// ```swift
/// struct ForgeAlarmMetadata: AlarmMetadata {}
/// ```
struct ForgeAlarmMetadata: AlarmMetadata {}

/// A failure with the code of Dart's `AlarmError`.
struct AlarmFailure: Error {
  let code: String
  let message: String

  static func failed(_ error: Error) -> AlarmFailure {
    AlarmFailure(code: "failed", message: String(describing: error))
  }
}

/// The one alarm, on AlarmKit. Its record lives in `UserDefaults`, so what
/// happened while the app was not running is caught up from AlarmKit's
/// alarms at the next launch.
@MainActor
final class SystemAlarm {
  static let shared = SystemAlarm()

  /// How far ahead "ring now" schedules, so the time is not already past
  /// when AlarmKit takes it.
  private static let ringNowLead: TimeInterval = 1
  private static let key = "forge_alarm.record"

  /// Called with the status map whenever the record changes.
  var onChange: (([String: Any]) -> Void)?

  private let manager = AlarmManager.shared
  private var watching: Task<Void, Never>?
  private(set) var record: AlarmRecord? {
    didSet {
      guard record != oldValue else { return }
      if let record, let data = try? JSONEncoder().encode(record) {
        UserDefaults.standard.set(data, forKey: Self.key)
      } else {
        UserDefaults.standard.removeObject(forKey: Self.key)
      }
      onChange?(status)
    }
  }

  private init() {
    if let data = UserDefaults.standard.data(forKey: Self.key) {
      record = try? JSONDecoder().decode(AlarmRecord.self, from: data)
    }
  }

  var status: [String: Any] { record?.channelMap ?? AlarmRecord.noneChannelMap }

  var authorization: String { Self.name(manager.authorizationState) }

  func requestAuthorization() async throws -> String {
    Self.name(try await manager.requestAuthorization())
  }

  /// Follows AlarmKit's alarms for the life of the process.
  func watch() {
    guard watching == nil else { return }
    if let alarms = try? manager.alarms { observe(alarms) }
    watching = Task { [weak self] in
      for await alarms in AlarmManager.shared.alarmUpdates {
        self?.observe(alarms)
      }
    }
  }

  /// Schedules the alarm at [at], replacing any earlier one once the new
  /// one is scheduled.
  func schedule(at: Date, window: TimeInterval?, snooze: TimeInterval, look: AlarmLook)
    async throws
  {
    if manager.authorizationState == .denied {
      throw AlarmFailure(code: "notAuthorized", message: "Alarms are not allowed")
    }
    let next = AlarmRecord(id: UUID(), at: at, window: window, snooze: snooze, look: look)
    do {
      _ = try await manager.schedule(id: next.id, configuration: Self.configuration(next))
    } catch {
      throw AlarmFailure.failed(error)
    }
    let previous = record
    record = next
    if let previous { try? manager.cancel(id: previous.id) }
  }

  /// Moves a scheduled alarm to now: a new AlarmKit alarm in a moment,
  /// then the old one cancelled. On failure the old one stays scheduled.
  /// An alarm already alerting or snoozed is left as it is.
  func ringNow() async throws {
    guard let current = record, current.phase != .stopped else {
      throw AlarmFailure(code: "noAlarm", message: "No alarm is set")
    }
    guard current.phase == .scheduled else { return }
    var next = current
    next.id = UUID()
    next.fireAt = Date().addingTimeInterval(Self.ringNowLead)
    do {
      _ = try await manager.schedule(id: next.id, configuration: Self.configuration(next))
    } catch {
      throw AlarmFailure.failed(error)
    }
    // The alarm may have rung, been cancelled or been replaced meanwhile.
    guard var latest = record, latest.id == current.id, latest.phase == .scheduled else {
      try? manager.cancel(id: next.id)
      return
    }
    latest.id = next.id
    latest.fireAt = next.fireAt
    record = latest
    try? manager.cancel(id: current.id)
  }

  /// Cancels the alarm, ringing or not, and forgets it.
  func cancel() {
    if let record { try? manager.cancel(id: record.id) }
    record = nil
  }

  private func observe(_ alarms: [Alarm]) {
    guard var next = record else { return }
    let observation: AlarmObservation
    switch alarms.first(where: { $0.id == next.id })?.state {
    case .scheduled: observation = .scheduled
    case .countdown: observation = .countdown
    case .paused: observation = .paused
    case .alerting: observation = .alerting
    case nil: observation = .absent
    @unknown default: return
    }
    if next.observe(observation, at: Date()) { record = next }
  }

  private static func configuration(_ record: AlarmRecord)
    -> AlarmManager.AlarmConfiguration<ForgeAlarmMetadata>
  {
    let look = record.look
    let snooze = AlarmButton(
      text: LocalizedStringResource(stringLiteral: look.snooze), textColor: .white,
      systemImageName: "zzz")
    let alert: AlarmPresentation.Alert
    if #available(iOS 26.1, *) {
      alert = AlarmPresentation.Alert(
        title: LocalizedStringResource(stringLiteral: look.title), secondaryButton: snooze,
        secondaryButtonBehavior: .countdown)
    } else {
      alert = AlarmPresentation.Alert(
        title: LocalizedStringResource(stringLiteral: look.title),
        stopButton: AlarmButton(
          text: LocalizedStringResource(stringLiteral: look.stop), textColor: .white,
          systemImageName: "stop.circle"),
        secondaryButton: snooze, secondaryButtonBehavior: .countdown)
    }
    let presentation = AlarmPresentation(
      alert: alert,
      countdown: AlarmPresentation.Countdown(
        title: LocalizedStringResource(stringLiteral: look.snoozed)))
    let tint = look.tint
    let attributes = AlarmAttributes(
      presentation: presentation, metadata: ForgeAlarmMetadata(),
      tintColor: Color(
        .sRGB, red: Double((tint >> 16) & 0xFF) / 255, green: Double((tint >> 8) & 0xFF) / 255,
        blue: Double(tint & 0xFF) / 255, opacity: Double(tint >> 24) / 255))
    return AlarmManager.AlarmConfiguration(
      countdownDuration: Alarm.CountdownDuration(preAlert: nil, postAlert: record.snooze),
      schedule: .fixed(record.fireAt), attributes: attributes)
  }

  private static func name(_ state: AlarmManager.AuthorizationState) -> String {
    switch state {
    case .notDetermined: "notDetermined"
    case .denied: "denied"
    case .authorized: "authorized"
    @unknown default: "notDetermined"
    }
  }
}
