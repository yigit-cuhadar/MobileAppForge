import Foundation

/// Where the one alarm stands, as Dart's `AlarmState` names it.
public enum AlarmPhase: String, Codable, Sendable {
  case scheduled, alerting, snoozed, stopped
}

/// What AlarmKit last said of the record's alarm.
public enum AlarmObservation: Equatable, Sendable {
  case scheduled, countdown, paused, alerting
  /// Not among AlarmKit's alarms any more: stopped, or cancelled outside
  /// the app.
  case absent
}

/// The texts and tint of the system alert, as the app passed them.
public struct AlarmLook: Codable, Equatable, Sendable {
  public var title: String
  /// Shown only below iOS 26.1, where the alert still takes a stop label.
  public var stop: String
  public var snooze: String
  /// The title while snoozed.
  public var snoozed: String
  /// 0xAARRGGBB.
  public var tint: UInt32

  public init(title: String, stop: String, snooze: String, snoozed: String, tint: UInt32) {
    self.title = title
    self.stop = stop
    self.snooze = snooze
    self.snoozed = snoozed
    self.tint = tint
  }
}

/// The one alarm, kept across launches: what the app set, the AlarmKit
/// alarm standing for it now, and what happened to it.
public struct AlarmRecord: Codable, Equatable, Sendable {
  /// The AlarmKit alarm's id; ringing now replaces it.
  public var id: UUID
  /// The set time.
  public var at: Date
  /// When the current AlarmKit alarm alerts: [at], or earlier once moved
  /// to now.
  public var fireAt: Date
  /// The wake window, in seconds, kept for the app; nil for a plain time.
  public var window: TimeInterval?
  /// The snooze length, in seconds.
  public var snooze: TimeInterval
  public var look: AlarmLook
  public var phase: AlarmPhase = .scheduled
  /// When it first alerted.
  public var rangAt: Date?
  public var snoozes = 0

  public init(
    id: UUID, at: Date, window: TimeInterval?, snooze: TimeInterval, look: AlarmLook
  ) {
    self.id = id
    self.at = at
    self.fireAt = at
    self.window = window
    self.snooze = snooze
    self.look = look
  }

  /// Moves the record by what AlarmKit says at [now]; whether it changed.
  ///
  /// A transition the app did not see (it was not running) is inferred
  /// where it can be: an alarm found snoozed or gone past its fire time
  /// rang at that time, and one found snoozed was snoozed at least once.
  @discardableResult
  public mutating func observe(_ observation: AlarmObservation, at now: Date) -> Bool {
    let before = self
    switch observation {
    case .alerting:
      if phase != .alerting {
        rangAt = rangAt ?? now
        phase = .alerting
      }
    case .countdown, .paused:
      switch phase {
      case .alerting:
        snoozes += 1
        phase = .snoozed
      case .scheduled where now >= fireAt:
        rangAt = rangAt ?? fireAt
        snoozes += 1
        phase = .snoozed
      case .scheduled, .snoozed, .stopped:
        break
      }
    case .scheduled:
      break
    case .absent:
      if phase != .stopped {
        if rangAt == nil && now >= fireAt { rangAt = fireAt }
        phase = .stopped
      }
    }
    return self != before
  }

  /// The record for Dart's `AlarmStatus`: times in milliseconds since the
  /// epoch, the window in milliseconds.
  public var channelMap: [String: Any] {
    var map: [String: Any] = [
      "state": phase.rawValue,
      "at": Self.millis(at),
      "snoozes": snoozes,
    ]
    if let window { map["window"] = Int((window * 1000).rounded()) }
    if let rangAt { map["rangAt"] = Self.millis(rangAt) }
    return map
  }

  /// Dart's `AlarmStatus` with no alarm.
  public static let noneChannelMap: [String: Any] = ["state": "none", "snoozes": 0]

  static func millis(_ date: Date) -> Int {
    Int((date.timeIntervalSince1970 * 1000).rounded())
  }
}
