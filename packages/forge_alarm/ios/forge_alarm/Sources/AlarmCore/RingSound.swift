import Foundation

/// How the ringing alarm is heard: its tone or, while the tone does not
/// play, the notification's sound, never both. The notification sounds
/// once when the tone stops and is posted again silent when the tone
/// plays again.
///
/// While the alarm rings, a check every [checkEvery], and every event
/// that may have stopped the tone (an interruption's end, a route change,
/// the app becoming active), asks [check] whether the tone plays. One that
/// does not is started again, except within [hold] of the app becoming
/// active: that may be for the notification's Stop or Snooze, which comes
/// first.
public struct RingSound: Equatable, Sendable {
  /// Seconds between checks while the alarm rings.
  public static let checkEvery: TimeInterval = 5
  /// Seconds between two looks at the tone's position that tell whether it
  /// moves.
  static let moveAfter: TimeInterval = 1
  /// Seconds the tone waits after the app becomes active.
  public static let hold: TimeInterval = 2

  /// The ringing notification to post again.
  public enum Notification: Equatable, Sendable {
    case sounding, silent
  }

  /// Whether the notification sounds, as the tone does not.
  public private(set) var fallback = false
  /// Until when the tone is not started again.
  public private(set) var heldUntil: Date?
  /// Where the tone was at an earlier check, and when.
  private var seen: Position?

  private struct Position: Equatable {
    let position: TimeInterval
    let at: Date
  }

  public init() {}

  /// The tone plays; the notification to post, if it changes.
  public mutating func toneStarted() -> Notification? {
    guard fallback else { return nil }
    fallback = false
    return .silent
  }

  /// The tone stopped or did not start; the notification to post, if it
  /// changes.
  public mutating func toneStopped() -> Notification? {
    guard !fallback else { return nil }
    fallback = true
    return .sounding
  }

  public mutating func becameActive(at now: Date) {
    heldUntil = now.addingTimeInterval(Self.hold)
  }

  /// Whether the tone waits at [now].
  public func held(at now: Date) -> Bool {
    heldUntil.map { now < $0 } ?? false
  }

  /// Whether the tone moves on: a player can say it plays while its
  /// [position] in the tone stands still, and then nothing is heard.
  public mutating func moves(position: TimeInterval, at now: Date) -> Bool {
    if let seen, now.timeIntervalSince(seen.at) < Self.moveAfter { return true }
    defer { seen = Position(position: position, at: now) }
    return position != seen?.position
  }

  /// With the tone [playing] or not at [now]: one that does not play is
  /// started again with [restart] (whether it started). While held,
  /// nothing changes: the notification stays as it is until the hold
  /// ends. The notification to post, if it changes.
  public mutating func check(playing: Bool, at now: Date, restart: () -> Bool) -> Notification? {
    if playing { return toneStarted() }
    if held(at: now) { return nil }
    seen = nil
    return restart() ? toneStarted() : toneStopped()
  }
}
