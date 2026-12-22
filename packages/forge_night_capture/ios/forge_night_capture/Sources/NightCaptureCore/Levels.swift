import Foundation

/// Sound levels in dBFS, as the night log defines `levelMean` and
/// `levelPeak`.
public enum Level {
  /// The level of silence, and the floor of every level.
  public static let silence = -120.0

  public static func meanSquare<C: Collection>(_ samples: C) -> Double
  where C.Element == Float {
    guard !samples.isEmpty else { return 0 }
    var sum = 0.0
    for sample in samples { sum += Double(sample) * Double(sample) }
    return sum / Double(samples.count)
  }

  public static func decibels(meanSquare: Double) -> Double {
    guard meanSquare > 0 else { return silence }
    return max(10 * log10(meanSquare), silence)
  }
}

/// An epoch's audio buffers: the mean of their mean squares and the
/// loudest one.
public struct LevelAccumulator {
  private var sum = 0.0
  private(set) var count = 0
  private var peak = 0.0

  public init() {}

  public mutating func add(meanSquare: Double) {
    sum += meanSquare
    count += 1
    peak = max(peak, meanSquare)
  }

  /// The epoch's mean and peak in dBFS (silence without buffers); the next
  /// epoch starts empty.
  public mutating func takeEpoch() -> (mean: Double, peak: Double) {
    defer { self = LevelAccumulator() }
    guard count > 0 else { return (Level.silence, Level.silence) }
    return (
      Level.decibels(meanSquare: sum / Double(count)),
      Level.decibels(meanSquare: peak)
    )
  }
}

/// The night's noise floor: the 10th percentile (nearest rank) of the
/// last 20 epochs' `levelMean`, or -60 dBFS until 10 exist. Its caller
/// leaves out those marked `playing` and keeps one for each [SessionMode].
public struct NoiseFloor {
  static let window = 20
  static let needed = 10
  static let initial = -60.0

  private var levels: [Double] = []

  public init() {}

  public mutating func add(levelMean: Double) {
    levels.append(levelMean)
    if levels.count > Self.window { levels.removeFirst() }
  }

  public var value: Double {
    guard levels.count >= Self.needed else { return Self.initial }
    let sorted = levels.sorted()
    // Nearest rank: the ceil(n / 10)-th smallest.
    return sorted[(sorted.count + 9) / 10 - 1]
  }
}
