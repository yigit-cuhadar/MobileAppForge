/// Which epochs a session writes, and the gaps between them.
///
/// Movement goes on without the microphone, as long as the process lives.
/// So an epoch the microphone was off in is written if its movement is
/// whole, and a pause costs only what the process was suspended in.
public struct EpochLedger {
  public private(set) var paused = false
  /// Whether the running epoch may lack a part: a pause touched it, or it
  /// follows one that nothing reached.
  private var cut = false
  /// The first epoch neither written nor covered by a gap.
  private var next = 0

  public init() {}

  public mutating func pause() {
    paused = true
    cut = true
  }

  public mutating func resume() { paused = false }

  /// Epoch [i] ended: whether it is written, and the gap before it, if any.
  public mutating func ended(
    _ i: Int, _ coverage: Coverage
  ) -> (written: Bool, gap: (fromI: Int, toI: Int)?) {
    let written = coverage == .movement || (coverage == .some && !cut)
    cut = paused || coverage == .nothing
    guard written else { return (false, nil) }
    defer { next = i + 1 }
    return (true, next < i ? (next, i) : nil)
  }

  /// The gap still open at the end, in epoch [current].
  public func end(current: Int) -> (fromI: Int, toI: Int)? {
    next < current ? (next, current) : nil
  }
}
