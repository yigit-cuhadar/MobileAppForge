import Foundation

public struct Epoch: Equatable {
  public let i: Int
  public let activity: Double
  public let moves: Int
  public let levelMean: Double
  public let levelPeak: Double

  public var line: String {
    NightLog.epoch(
      i: i, activity: activity, moves: moves, levelMean: levelMean, levelPeak: levelPeak)
  }

  /// The index of the epoch running [elapsed] seconds after the start.
  public static func index(elapsed: TimeInterval) -> Int {
    Int((elapsed / Double(NightLog.epochSeconds)).rounded(.down))
  }
}

/// Collects one epoch's accelerometer samples and audio buffers.
public struct EpochBuilder {
  private var motion = MotionCounter()
  private var levels = LevelAccumulator()

  public init() {}

  public mutating func addAcceleration(x: Double, y: Double, z: Double) {
    motion.add(x: x, y: y, z: z)
  }

  public mutating func addBuffer(meanSquare: Double) {
    levels.add(meanSquare: meanSquare)
  }

  /// Epoch [i] from what was added since the last take.
  public mutating func take(i: Int) -> Epoch {
    let (activity, moves) = motion.takeEpoch()
    let (mean, peak) = levels.takeEpoch()
    return Epoch(i: i, activity: activity, moves: moves, levelMean: mean, levelPeak: peak)
  }

  /// Drops what was added since the last take; the movement state
  /// carries on.
  public mutating func discard() {
    _ = take(i: 0)
  }
}
