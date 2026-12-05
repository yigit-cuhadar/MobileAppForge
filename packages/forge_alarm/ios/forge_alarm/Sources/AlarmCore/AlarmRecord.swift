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
  /// Snoozes allowed before the alert offers only Stop; nil for no limit.
  public var snoozeLimit: Int?
  public var look: AlarmLook
  /// Whether the current AlarmKit alarm's alert has a snooze button.
  public var snoozeOffered: Bool
  public var phase: AlarmPhase = .scheduled
  /// When it first alerted.
  public var rangAt: Date?
  public var snoozes = 0
  /// When it was last seen snoozed.
  public var snoozedAt: Date?

  public init(
    id: UUID, at: Date, window: TimeInterval?, snooze: TimeInterval, snoozeLimit: Int?,
    look: AlarmLook
  ) {
    self.id = id
    self.at = at
    self.fireAt = at
    self.window = window
    self.snooze = snooze
    self.snoozeLimit = snoozeLimit
    self.look = look
    self.snoozeOffered = snoozeLimit.map { $0 > 0 } ?? true
  }

  /// Whether the next alert may still offer snooze.
  public var mayOfferSnooze: Bool { snoozeLimit.map { snoozes < $0 } ?? true }

  /// Whether the alarm rings now and its alert offers snooze.
  public var canSnooze: Bool { phase == .alerting && snoozeOffered && mayOfferSnooze }

  /// When the snoozed alarm rings again; nil unless snoozed.
  public var ringsAgainAt: Date? {
    guard phase == .snoozed, let snoozedAt else { return nil }
    return snoozedAt.addingTimeInterval(snooze)
  }

  /// When the snoozed alarm must alert again from an alarm without snooze:
  /// the limit was reached while the current one still offers it. Nil
  /// otherwise.
  public var stopOnlyAlertAt: Date? {
    guard snoozeOffered, !mayOfferSnooze else { return nil }
    return ringsAgainAt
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
        // First seen ringing (perhaps after snoozes the app missed): it
        // rang no later than its fire time.
        rangAt = rangAt ?? min(now, fireAt)
        phase = .alerting
      }
    case .countdown, .paused:
      switch phase {
      case .alerting:
        snoozes += 1
        snoozedAt = now
        phase = .snoozed
      case .scheduled where now >= fireAt:
        rangAt = rangAt ?? fireAt
        snoozes += 1
        snoozedAt = now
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
  /// epoch, the window and the snooze in milliseconds.
  public var channelMap: [String: Any] {
    var map: [String: Any] = [
      "state": phase.rawValue,
      "at": Self.millis(at),
      "snoozes": snoozes,
      "canSnooze": canSnooze,
      "snooze": Int((snooze * 1000).rounded()),
    ]
    if let window { map["window"] = Int((window * 1000).rounded()) }
    if let rangAt { map["rangAt"] = Self.millis(rangAt) }
    if let ringsAgainAt { map["ringsAgainAt"] = Self.millis(ringsAgainAt) }
    return map
  }

  /// Dart's `AlarmStatus` with no alarm.
  public static let noneChannelMap: [String: Any] = [
    "state": "none", "snoozes": 0, "canSnooze": false,
  ]

  static func millis(_ date: Date) -> Int {
    Int((date.timeIntervalSince1970 * 1000).rounded())
  }
}
