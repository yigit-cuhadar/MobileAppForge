/// The shared audio session as the listening sets and restores it.
public protocol AudioSessionControl {
  associatedtype Saved
  func current() -> Saved
  /// Sets the listening's own session and activates it.
  func configure() throws
  func restore(_ saved: Saved)
}

/// The audio session borrowed while listening. [borrow] saves the session
/// as found, only the first time (a resume after an interruption keeps
/// it), and sets its own; [giveBack] restores what was found, once.
public struct SessionLoan<Control: AudioSessionControl> {
  private let control: Control
  private var found = FoundSession<Control.Saved>()

  public init(_ control: Control) {
    self.control = control
  }

  /// On failure the session is given back.
  public mutating func borrow() throws {
    found.save(control.current)
    do {
      try control.configure()
    } catch {
      giveBack()
      throw error
    }
  }

  public mutating func giveBack() {
    if let saved = found.take() { control.restore(saved) }
  }
}
