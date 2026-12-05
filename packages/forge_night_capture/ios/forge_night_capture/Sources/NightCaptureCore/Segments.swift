/// A stretch of loud audio cut during the night, as its `sound` line holds
/// it. Times are seconds from the session's start; [at] includes the
/// pre-roll.
public struct SoundSegment: Equatable {
  public let at: Double
  public let seconds: Double
  public let peak: Double

  public init(at: Double, seconds: Double, peak: Double) {
    self.at = at
    self.seconds = seconds
    self.peak = peak
  }
}

/// Cuts loud stretches from the buffers' levels, nothing else.
///
/// - Loud: a buffer at least 15 dB above the noise floor.
/// - A segment opens after 0.2 s of loud audio, starting up to 1 s before
///   that audio began (as much as the ring holds).
/// - It closes after 2 s without loud audio, or at 15 s; still loud at
///   15 s, the next one opens at once.
/// - Muted (while the app plays a sound of its own, such as an alarm),
///   nothing opens; unmuted, no pre-roll reaches back into the muted time.
public struct Segmenter {
  static let loudAbove = 15.0
  static let openAfter = 0.2
  static let preRoll = 1.0
  static let quietToClose = 2.0
  static let longest = 15.0
  /// A night's safety limit.
  public static let limit = 2000

  public enum Output: Equatable {
    /// Write the audio from [at] on: the ring's part up to the current
    /// buffer's end, then every buffer until it closes.
    case open(at: Double)
    case close(SoundSegment)
  }

  private struct Open {
    let at: Double
    var lastLoud: Double
    var peak: Double
  }

  private var run: (start: Double, peak: Double)?
  private var open: Open?
  private var muted = false
  /// Where the audio a pre-roll may take starts: the last unmute.
  private var heardFrom = -Double.infinity

  public init() {}

  public var isOpen: Bool { open != nil }

  /// One buffer, from [at] for [duration]; [buffered] is how many seconds
  /// of audio the ring holds up to this buffer's end, this buffer included.
  public mutating func level(
    _ level: Double, floor: Double, at: Double, duration: Double, buffered: Double
  ) -> [Output] {
    guard !muted else { return [] }
    let now = at + duration
    let loud = level >= floor + Self.loudAbove
    if var segment = open {
      if loud {
        segment.lastLoud = now
        segment.peak = max(segment.peak, level)
      }
      open = segment
      if now - segment.lastLoud >= Self.quietToClose || now - segment.at >= Self.longest {
        var out = [close(at: now)]
        if loud {
          open = Open(at: now, lastLoud: now, peak: level)
          out.append(.open(at: now))
        }
        return out
      }
      return []
    }
    guard loud else {
      run = nil
      return []
    }
    let start = run?.start ?? at
    let peak = max(run?.peak ?? level, level)
    run = (start, peak)
    guard now - start >= Self.openAfter - 1e-9 else { return [] }
    run = nil
    let from = max(start - Self.preRoll, now - buffered, heardFrom)
    open = Open(at: from, lastLoud: now, peak: peak)
    return [.open(at: from)]
  }

  /// Closes the open segment at [at], as capture stops or pauses.
  public mutating func finish(at: Double) -> [Output] {
    run = nil
    guard open != nil else { return [] }
    return [close(at: at)]
  }

  /// Mutes or unmutes at [at]; muting closes the open segment there.
  public mutating func setMuted(_ muted: Bool, at: Double) -> [Output] {
    guard muted != self.muted else { return [] }
    self.muted = muted
    if muted { return finish(at: at) }
    heardFrom = at
    return []
  }

  private mutating func close(at end: Double) -> Output {
    let segment = open!
    open = nil
    return .close(SoundSegment(at: segment.at, seconds: end - segment.at, peak: segment.peak))
  }
}
