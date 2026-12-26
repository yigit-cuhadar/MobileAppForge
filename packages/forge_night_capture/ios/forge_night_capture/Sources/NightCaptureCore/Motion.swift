import Foundation

/// An epoch's movement from accelerometer samples (in g), as the night log
/// defines `activity` and `moves`. The high-pass state and the quiet run
/// carry across epochs; only the sums start again.
public struct MotionCounter {
  static let alpha = 0.9
  static let moveThreshold = 0.015
  /// One second at 25 Hz.
  static let quietSamples = 25
  static let epochSamples = quietSamples * NightLog.epochSeconds

  private var previous: (x: Double, y: Double, z: Double)?
  private var filtered = (x: 0.0, y: 0.0, z: 0.0)
  /// Consecutive samples not above the threshold. It starts at 0, so the
  /// first second of a session counts no move.
  private var quietRun = 0
  /// The epoch's samples so far.
  private(set) var samples = 0
  private var activity = 0.0
  private var moves = 0

  public init() {}

  public mutating func add(x: Double, y: Double, z: Double) {
    if let p = previous {
      filtered = (
        Self.alpha * (filtered.x + x - p.x),
        Self.alpha * (filtered.y + y - p.y),
        Self.alpha * (filtered.z + z - p.z)
      )
    }
    previous = (x, y, z)
    samples += 1
    let magnitude = (filtered.x * filtered.x + filtered.y * filtered.y
      + filtered.z * filtered.z).squareRoot()
    activity += magnitude
    if magnitude > Self.moveThreshold {
      if quietRun >= Self.quietSamples { moves += 1 }
      quietRun = 0
    } else {
      quietRun += 1
    }
  }

  /// The epoch's activity and moves; the next epoch starts from zero.
  public mutating func takeEpoch() -> (activity: Double, moves: Int) {
    defer {
      samples = 0
      activity = 0
      moves = 0
    }
    return (activity, moves)
  }
}
