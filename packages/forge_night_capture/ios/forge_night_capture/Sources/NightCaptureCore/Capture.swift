/// Which epochs a session counts, and the gaps a pause leaves. `current`
/// is always the index of the epoch running now.
public struct EpochLedger {
  /// Epochs before it are written or covered by a gap.
  public private(set) var firstCounted = 0
  private var gapFrom: Int?

  public init() {}

  public var paused: Bool { gapFrom != nil }

  /// Whether epoch [i], just ended, is written.
  public func counts(_ i: Int) -> Bool { !paused && i >= firstCounted }

  public mutating func pause(current: Int) {
    guard gapFrom == nil else { return }
    gapFrom = max(current, firstCounted)
  }

  /// Capture goes on from the next epoch; the gap to write, if any epoch
  /// is missing.
  public mutating func resume(current: Int) -> (fromI: Int, toI: Int)? {
    guard let from = gapFrom else { return nil }
    gapFrom = nil
    let to = max(current + 1, firstCounted)
    firstCounted = to
    return to > from ? (from, to) : nil
  }

  /// At the end: a gap still open, and the `end` line's `i`.
  public func end(current: Int) -> (gap: (fromI: Int, toI: Int)?, i: Int) {
    guard let from = gapFrom else { return (nil, max(current, firstCounted)) }
    let to = max(current, from)
    return (to > from ? (from, to) : nil, to)
  }
}
