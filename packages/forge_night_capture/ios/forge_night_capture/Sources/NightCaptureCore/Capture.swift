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

/// Decides which audio the classifier hears, so it gets contiguous
/// stretches: it opens with a buffer at least 10 dB above the floor, with
/// [preRoll] seconds of audio before it, and stays open until the level
/// has been under that for more than [hold] seconds.
public struct ClassifierGate {
  public static let preRoll = 1.0
  static let hold = 3.0

  public enum Decision: Equatable {
    case skip
    /// Feed the last [preRoll] seconds, then this buffer.
    case open
    case feed
  }

  private var isOpen = false
  private var quiet = 0.0

  public init() {}

  public mutating func next(level: Double, floor: Double, duration: Double) -> Decision {
    if EventDetector.shouldClassify(level: level, floor: floor) {
      quiet = 0
      if isOpen { return .feed }
      isOpen = true
      return .open
    }
    guard isOpen else { return .skip }
    quiet += duration
    if quiet > Self.hold {
      isOpen = false
      return .skip
    }
    return .feed
  }
}

/// The classifier counts the frames it was fed as one contiguous stream;
/// this maps its times back to seconds from the session's start.
public struct AnalyzerTimeline {
  public let sampleRate: Double
  /// The analyzer frame each contiguous stretch starts at, and its session
  /// time.
  private var stretches: [(frame: Int64, at: Double)] = []
  /// Frames fed so far: the position of the next one.
  public private(set) var frames: Int64 = 0

  public init(sampleRate: Double) {
    self.sampleRate = sampleRate
  }

  /// [count] frames are fed whose first is [at] seconds from the start.
  public mutating func feed(count: Int, at: Double) {
    if let last = stretches.last {
      let expected = last.at + Double(frames - last.frame) / sampleRate
      if abs(expected - at) > 0.5 / sampleRate { stretches.append((frames, at)) }
    } else {
      stretches.append((frames, at))
    }
    frames += Int64(count)
    if stretches.count > 64 { stretches.removeFirst() }
  }

  /// The session time just after the last frame fed.
  public var end: Double? {
    stretches.last.map { $0.at + Double(frames - $0.frame) / sampleRate }
  }

  /// How many of the [available] samples just before [at] to feed as
  /// pre-roll: up to [ClassifierGate.preRoll] seconds, never audio already
  /// fed.
  public func preRollCount(before at: Double, available: Int) -> Int {
    var seconds = ClassifierGate.preRoll
    if let end { seconds = min(seconds, max(0, at - end)) }
    return min(available, Int((seconds * sampleRate).rounded()))
  }

  /// The session time of the analyzer's [seconds] into its stream.
  public func sessionTime(analyzerSeconds seconds: Double) -> Double {
    let frame = Int64((seconds * sampleRate).rounded())
    guard let stretch = stretches.last(where: { $0.frame <= frame }) ?? stretches.first else {
      return seconds
    }
    return stretch.at + Double(frame - stretch.frame) / sampleRate
  }
}
