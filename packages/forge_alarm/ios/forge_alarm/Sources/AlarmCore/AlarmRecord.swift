import Foundation

/// Where the one alarm stands, as Dart's `AlarmState` names it.
public enum AlarmPhase: String, Codable, Sendable {
  case scheduled, alerting, snoozed, stopped
}

/// The ringing notification's texts, as the app passed them.
public struct AlarmLook: Codable, Equatable, Sendable {
  public var title: String
  /// The Snooze action's title.
  public var snooze: String
  /// The Stop action's title.
  public var stop: String

  public init(title: String, snooze: String, stop: String) {
    self.title = title
    self.snooze = snooze
    self.stop = stop
  }
}

/// The tone the alarm loops: a Flutter asset of the app, and how long its
/// volume takes to rise from near silence to full.
public struct AlarmTone: Codable, Equatable, Sendable {
  public var asset: String
  /// Seconds.
  public var ramp: TimeInterval

  public init(asset: String, ramp: TimeInterval) {
    self.asset = asset
    self.ramp = ramp
  }

  /// The volume from which the ramp starts: -40 dB.
  public static let floor: Float = 0.01

  /// The player's volume [elapsed] seconds into ringing. It rises evenly
  /// in decibels, which the ear hears as even, from [floor] to 1.
  public func volume(after elapsed: TimeInterval) -> Float {
    guard ramp > 0, elapsed < ramp else { return 1 }
    return Self.floor * powf(1 / Self.floor, Float(max(0, elapsed) / ramp))
  }
}

/// The one alarm, kept across launches: what the app set and what happened
/// to it. The app's process rings it; the record says when.
public struct AlarmRecord: Codable, Equatable, Sendable {
  /// The set time.
  public var at: Date
  /// When it rings by itself: [at], or earlier once rung now.
  public var fireAt: Date
  /// The wake window, in seconds, kept for the app; nil for a plain time.
  public var window: TimeInterval?
  /// The snooze length, in seconds.
  public var snooze: TimeInterval
  /// Snoozes allowed before only Stop is offered; nil for no limit.
  public var snoozeLimit: Int?
  /// The latest a snoozed ring may come; nil for none.
  public var snoozeUntil: Date?
  public var look: AlarmLook
  public var tone: AlarmTone
  public var phase: AlarmPhase = .scheduled
  /// When it first rang.
  public var rangAt: Date?
  public var snoozes = 0
  /// When it was last snoozed.
  public var snoozedAt: Date?

  public init(
    at: Date, window: TimeInterval?, snooze: TimeInterval, snoozeLimit: Int?, snoozeUntil: Date?,
    look: AlarmLook, tone: AlarmTone
  ) {
    self.at = at
    self.fireAt = at
    self.window = window
    self.snooze = snooze
    self.snoozeLimit = snoozeLimit
    self.snoozeUntil = snoozeUntil
    self.look = look
    self.tone = tone
  }

  /// Whether it rings at [now] and may still be snoozed: under the snooze
  /// limit, and the snooze would end by [snoozeUntil].
  public func canSnooze(at now: Date) -> Bool {
    guard phase == .alerting, snoozeLimit.map({ snoozes < $0 }) ?? true else { return false }
    return snoozeUntil.map { now.addingTimeInterval(snooze) <= $0 } ?? true
  }

  /// When [snoozeUntil] ends snoozing while it rings: the notification
  /// then offers Stop only. Nil without a deadline or when not ringing.
  public var snoozeClosesAt: Date? {
    guard phase == .alerting, let snoozeUntil else { return nil }
    return snoozeUntil.addingTimeInterval(-snooze)
  }

  /// When the snoozed alarm rings again; nil unless snoozed.
  public var ringsAgainAt: Date? {
    guard phase == .snoozed, let snoozedAt else { return nil }
    return snoozedAt.addingTimeInterval(snooze)
  }

  /// When it next rings by itself; nil while ringing or stopped.
  public var nextRingAt: Date? {
    switch phase {
    case .scheduled: fireAt
    case .snoozed: ringsAgainAt
    case .alerting, .stopped: nil
    }
  }

  /// Rings at [now], set or snoozed; whether it changed.
  @discardableResult
  public mutating func ring(at now: Date) -> Bool {
    guard phase == .scheduled || phase == .snoozed else { return false }
    if phase == .scheduled { fireAt = min(fireAt, now) }
    rangAt = rangAt ?? now
    phase = .alerting
    return true
  }

  /// Snoozes the ringing alarm at [now] unless the limit is reached;
  /// whether it changed.
  @discardableResult
  public mutating func snooze(at now: Date) -> Bool {
    guard canSnooze(at: now) else { return false }
    snoozes += 1
    snoozedAt = now
    phase = .snoozed
    return true
  }

  /// Stops it, ringing or snoozed; whether it changed.
  @discardableResult
  public mutating func stop() -> Bool {
    guard phase == .alerting || phase == .snoozed else { return false }
    phase = .stopped
    return true
  }

  /// How late a ring may still sound, in seconds. A suspended process
  /// fires its timer only once it runs again, possibly hours on.
  public static let lateLimit: TimeInterval = 120

  /// Misses a next ring due more than [grace] seconds before [now]: it is
  /// stopped without sounding, so [rangAt] stays as it was (nil when it
  /// never rang). Whether it changed.
  @discardableResult
  public mutating func miss(at now: Date, grace: TimeInterval) -> Bool {
    guard let next = nextRingAt, now.timeIntervalSince(next) > grace else { return false }
    phase = .stopped
    return true
  }

  /// At launch the process that would ring it is a new one: an alarm that
  /// was ringing is stopped and keeps its [rangAt]; one whose next ring
  /// came due more than [lateLimit] ago, while no process ran, is missed,
  /// as a timer that fires late is. Whether it changed.
  @discardableResult
  public mutating func catchUp(at now: Date) -> Bool {
    if phase == .alerting { return stop() }
    return miss(at: now, grace: Self.lateLimit)
  }

  /// What the timer of the next ring does when it fires at [now].
  public enum Firing: Equatable, Sendable {
    /// No next ring.
    case none
    /// Not due: the wall clock was set back since arming. Arm again.
    case wait
    /// Due more than [lateLimit] ago, as when the process was suspended
    /// past it: now stopped without sounding.
    case missed
    /// Ring now.
    case ring
  }

  /// The timer fired at [now]: waits, misses (and stops) or rings.
  public mutating func fire(at now: Date) -> Firing {
    guard let due = nextRingAt else { return .none }
    guard due <= now else { return .wait }
    return miss(at: now, grace: Self.lateLimit) ? .missed : .ring
  }

  /// The record at [now] for Dart's `AlarmStatus`: times in milliseconds
  /// since the epoch, the window and the snooze in milliseconds.
  public func channelMap(at now: Date) -> [String: Any] {
    var map: [String: Any] = [
      "state": phase.rawValue,
      "at": Self.millis(at),
      "snoozes": snoozes,
      "canSnooze": canSnooze(at: now),
      "snooze": Int((snooze * 1000).rounded()),
    ]
    if let window { map["window"] = Int((window * 1000).rounded()) }
    if let rangAt { map["rangAt"] = Self.millis(rangAt) }
    if let ringsAgainAt { map["ringsAgainAt"] = Self.millis(ringsAgainAt) }
    if let snoozeUntil { map["snoozeUntil"] = Self.millis(snoozeUntil) }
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
