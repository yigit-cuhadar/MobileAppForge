/// The audio session's category as the alarm tells them apart.
public enum SessionUse: Sendable {
  /// The alarm's own, or one of the app's that plays through the silent
  /// switch.
  case playback
  /// One of the app's that records, a night's say: the tone plays within
  /// it.
  case playAndRecord
  /// One the app has not set up for sound (`soloAmbient`), or did for
  /// something else.
  case other
}

/// The audio session the ringing borrowed: one in [SessionUse.other] is
/// set to `playback` while the tone plays and given back when the ringing
/// ends.
///
/// A part of the app that takes the session over while the alarm rings (a
/// night started then) saves the alarm's `playback` as what to give back.
/// The alarm then owes its session: when that part gives back `playback`
/// the alarm gives back what it borrowed, or holds it again if it rings.
public struct SessionLoan<Session> {
  /// What the alarm replaced, while it holds the session.
  public private(set) var borrowed: Session?
  /// What the alarm replaced, while another part of the app holds the
  /// session since the ringing ended.
  public private(set) var owed: Session?

  public init() {}

  /// Before the tone plays, in [use]: whether to set `playback`. [found]
  /// reads the session to give back after.
  public mutating func ring(in use: SessionUse, found: () -> Session) -> Bool {
    switch use {
    case .playback:
      if borrowed == nil, let owed {
        borrowed = owed
        self.owed = nil
      }
      return false
    case .playAndRecord:
      return false
    case .other:
      // Taken from under the ringing and given up: what it first found is
      // still what to give back.
      if borrowed == nil { borrowed = found() }
      owed = nil
      return true
    }
  }

  /// The ringing ended in [use]: the session to give back now, if any.
  public mutating func end(in use: SessionUse) -> Session? {
    guard let borrowed else { return nil }
    self.borrowed = nil
    switch use {
    case .playback: return borrowed
    case .playAndRecord:
      owed = borrowed
      return nil
    case .other: return nil
    }
  }

  /// The session is now in [use], the alarm [ringing] or not: the session
  /// to give back now, if any.
  public mutating func changed(to use: SessionUse, ringing: Bool) -> Session? {
    guard let owed else { return nil }
    switch use {
    case .playback:
      self.owed = nil
      if ringing {
        borrowed = owed
        return nil
      }
      return owed
    case .playAndRecord:
      return nil
    case .other:
      self.owed = nil
      return nil
    }
  }

  /// The media services reset: the session is the system's default, with
  /// nothing to give back.
  public mutating func reset() {
    borrowed = nil
    owed = nil
  }
}
