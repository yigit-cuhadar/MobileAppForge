/// The audio session as a night found it, to give back when the night
/// ends. Only the night's start saves it: a restart or resume after an
/// interruption, a route change or a media services reset runs the same
/// setup, but the session then is the night's own (or an alarm's), never
/// what the night found.
public struct FoundSession<Session> {
  public private(set) var saved: Session?

  public init() {}

  /// Saves [read]'s session unless one is already saved; [read] runs only
  /// then.
  public mutating func save(_ read: () -> Session) {
    if saved == nil { saved = read() }
  }

  /// The saved session, once: the next night saves again.
  public mutating func take() -> Session? {
    defer { saved = nil }
    return saved
  }
}
