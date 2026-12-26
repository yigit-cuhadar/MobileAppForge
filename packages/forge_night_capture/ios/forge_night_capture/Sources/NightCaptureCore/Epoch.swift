import Foundation

public struct Epoch: Equatable {
  public let i: Int
  public let activity: Double
  public let moves: Int
  public let levelMean: Double
  public let levelPeak: Double
  /// The app played a sound of its own in it, so its levels do not
  /// compare with the others'.
  public var playing = false

  public var line: String {
    NightLog.epoch(
      i: i, activity: activity, moves: moves, levelMean: levelMean, levelPeak: levelPeak,
      playing: playing)
  }

  /// The index of the epoch running [elapsed] seconds after the start.
  public static func index(elapsed: TimeInterval) -> Int {
    Int((elapsed / Double(NightLog.epochSeconds)).rounded(.down))
  }
}

/// How much of an epoch arrived.
public enum Coverage {
  /// Neither movement nor sound: the process was suspended.
  case nothing
  case some
  /// At least four fifths of its movement.
  case movement
}

/// Collects one epoch's accelerometer samples and audio buffers.
public struct EpochBuilder {
  private var motion = MotionCounter()
  private var levels = LevelAccumulator()
  /// Whether the app plays a sound of its own; every epoch it did so in,
  /// however briefly, is marked.
  public var playing = false {
    didSet { played = played || playing }
  }
  private var played = false

  public init() {}

  public mutating func addAcceleration(x: Double, y: Double, z: Double) {
    motion.add(x: x, y: y, z: z)
  }

  public mutating func addBuffer(meanSquare: Double) {
    levels.add(meanSquare: meanSquare)
  }

  /// What was added since the last take.
  public var coverage: Coverage {
    if motion.samples >= MotionCounter.epochSamples * 4 / 5 { return .movement }
    return motion.samples > 0 || levels.count > 0 ? .some : .nothing
  }

  /// Epoch [i] from what was added since the last take; the movement state
  /// carries on.
  public mutating func take(i: Int) -> Epoch {
    let (activity, moves) = motion.takeEpoch()
    let (mean, peak) = levels.takeEpoch()
    defer { played = playing }
    return Epoch(
      i: i, activity: activity, moves: moves, levelMean: mean, levelPeak: peak, playing: played)
  }
}
