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

  /// How far ahead a replacement alarm is scheduled, so the time is not
  /// already past when AlarmKit takes it. An alarm due sooner is left alone.
  private static let lead: TimeInterval = 1
  private static var soon: Date { Date().addingTimeInterval(lead) }
  private static let notAuthorized = AlarmFailure(
    code: "notAuthorized", message: "Alarms are not allowed")
  private static let key = "forge_alarm.record"

  /// Called with the status map whenever the record changes.
  var onChange: (([String: Any]) -> Void)?

  private let manager = AlarmManager.shared
  private var watching: Task<Void, Never>?
  /// Bumped by schedule and cancel: an await that finds it moved was
  /// overtaken.
  private var generation = 0
  private var replacing = false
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
  /// one is scheduled. A later schedule or cancel overtakes it.
  func schedule(
    at: Date, window: TimeInterval?, snooze: TimeInterval, snoozeLimit: Int?, look: AlarmLook
  ) async throws {
    if manager.authorizationState == .denied { throw Self.notAuthorized }
    generation += 1
    let mine = generation
    let next = AlarmRecord(
      id: UUID(), at: at, window: window, snooze: snooze, snoozeLimit: snoozeLimit, look: look)
    do {
      _ = try await manager.schedule(id: next.id, configuration: Self.configuration(next))
    } catch {
      // Scheduling asks for authorization when it was never asked.
      throw manager.authorizationState == .denied ? Self.notAuthorized : AlarmFailure.failed(error)
    }
    guard generation == mine else {
      try? manager.cancel(id: next.id)
      return
    }
    let previous = record
    record = next
    if let previous { try? manager.cancel(id: previous.id) }
  }

  /// Moves a scheduled alarm to now: a new AlarmKit alarm in a moment,
  /// then the old one cancelled. On failure the old one stays scheduled.
  /// An alarm already alerting or snoozed, or about to ring anyway, is left
  /// as it is.
  func ringNow() async throws {
    guard let current = record, current.phase != .stopped else {
      throw AlarmFailure(code: "noAlarm", message: "No alarm is set")
    }
    guard current.phase == .scheduled, current.fireAt > Self.soon else { return }
    let mine = generation
    var next = current
    next.id = UUID()
    next.fireAt = Date().addingTimeInterval(Self.lead)
    do {
      _ = try await manager.schedule(id: next.id, configuration: Self.configuration(next))
    } catch {
      throw AlarmFailure.failed(error)
    }
    // Meanwhile the alarm may have rung or come due, or been cancelled or
    // replaced.
    guard generation == mine, var latest = record, latest.id == current.id,
      latest.phase == .scheduled, latest.fireAt > Self.soon
    else {
      try? manager.cancel(id: next.id)
      return
    }
    latest.id = next.id
    latest.fireAt = next.fireAt
    record = latest
    try? manager.cancel(id: current.id)
  }

  /// Snoozes the ringing alarm, as its alert's Snooze button does. An
  /// alarm not ringing, or whose alert offers no snooze, is left as it is.
  func snooze() throws {
    guard var next = record, next.canSnooze else { return }
    do {
      try manager.countdown(id: next.id)
    } catch {
      throw AlarmFailure.failed(error)
    }
    if next.observe(.countdown, at: Date()) {
      record = next
      offerStopOnly()
    }
  }

  /// The alert's Stop, through [StopAlarmIntent]: stopped at once,
  /// before AlarmKit's update arrives.
  func stopFromAlert(id: Alarm.ID) {
    try? manager.stop(id: id)
    guard var next = record, next.id == id else { return }
    if next.observe(.absent, at: Date()) { record = next }
  }

  /// Cancels the alarm, ringing or not, and forgets it.
  func cancel() {
    generation += 1
    if let record { try? manager.cancel(id: record.id) }
    record = nil
  }

  /// Once the snooze limit is reached, replaces the snoozed alarm with one
  /// that alerts at the same time and offers only Stop. Needs the process
  /// to see the snooze; on failure the snoozed alarm still rings.
  private func offerStopOnly() {
    guard !replacing, let current = record, let alertAt = current.stopOnlyAlertAt,
      alertAt > Self.soon
    else { return }
    replacing = true
    let mine = generation
    var next = current
    next.id = UUID()
    next.fireAt = alertAt
    next.snoozeOffered = false
    Task {
      defer { replacing = false }
      do {
        _ = try await manager.schedule(id: next.id, configuration: Self.configuration(next))
      } catch {
        return
      }
      guard generation == mine, var latest = record, latest.id == current.id,
        latest.phase == .snoozed, latest.stopOnlyAlertAt.map({ $0 > Self.soon }) == true
      else {
        try? manager.cancel(id: next.id)
        return
      }
      latest.id = next.id
      latest.fireAt = next.fireAt
      latest.snoozeOffered = false
      record = latest
      try? manager.cancel(id: current.id)
    }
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
    if next.observe(observation, at: Date()) {
      record = next
      offerStopOnly()
    }
  }

  private static func configuration(_ record: AlarmRecord)
    -> AlarmManager.AlarmConfiguration<ForgeAlarmMetadata>
  {
    let look = record.look
    let title = LocalizedStringResource(stringLiteral: look.title)
    let snooze =
      record.snoozeOffered
      ? AlarmButton(
        text: LocalizedStringResource(stringLiteral: look.snooze), textColor: .white,
        systemImageName: "zzz") : nil
    let behavior: AlarmPresentation.Alert.SecondaryButtonBehavior? =
      snooze == nil ? nil : .countdown
    let alert: AlarmPresentation.Alert
    if #available(iOS 26.1, *) {
      alert = AlarmPresentation.Alert(
        title: title, secondaryButton: snooze, secondaryButtonBehavior: behavior)
    } else {
      alert = AlarmPresentation.Alert(
        title: title,
        stopButton: AlarmButton(
          text: LocalizedStringResource(stringLiteral: look.stop), textColor: .white,
          systemImageName: "stop.circle"),
        secondaryButton: snooze, secondaryButtonBehavior: behavior)
    }
    let presentation = AlarmPresentation(
      alert: alert,
      countdown: snooze == nil
        ? nil : AlarmPresentation.Countdown(title: LocalizedStringResource(stringLiteral: look.snoozed)))
    let tint = look.tint
    let attributes = AlarmAttributes(
      presentation: presentation, metadata: ForgeAlarmMetadata(),
      tintColor: Color(
        .sRGB, red: Double((tint >> 16) & 0xFF) / 255, green: Double((tint >> 8) & 0xFF) / 255,
        blue: Double(tint & 0xFF) / 255, opacity: Double(tint >> 24) / 255))
    return AlarmManager.AlarmConfiguration(
      countdownDuration: snooze == nil
        ? nil : Alarm.CountdownDuration(preAlert: nil, postAlert: record.snooze),
      schedule: .fixed(record.fireAt), attributes: attributes,
      stopIntent: StopAlarmIntent(alarmID: record.id))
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
