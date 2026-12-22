/// The mode of the night's play-and-record audio session. `measurement`
/// records the microphone as it is but plays the app's own sounds far
/// below their level; `playback` (the system's default mode) plays them as
/// loud as without a recording, and records through its input processing.
public enum SessionMode: String {
  case measurement, playback
}

/// Which mode the session should be in: `playback` while the app plays a
/// sound of its own, `measurement` the rest of the night. Times are
/// seconds from the session's start.
///
/// - Sounds that start change it at once, sounds that stop only [release]
///   later, so quick taps on play and pause make one change.
/// - The recording comes first. An engine that stops with a change is
///   built again, which iOS may refuse in the background, and a night
///   without its microphone is suspended. So in the background the mode
///   changes only when the last change showed that the engine runs on
///   through one; otherwise the change waits until the app is in front. A
///   night therefore begins in `playback` and changes at once, in front.
/// - A `playback` refused is tried again 1, 2, 4... epochs later.
/// - Loud stretches are cut only in `measurement`, from [settle] after the
///   change: levels of the two modes do not compare.
public struct ModePlan {
  public static let release = 3.0
  public static let settle = 1.0

  /// The mode the session is in.
  public private(set) var mode = SessionMode.playback
  /// Whether the app plays a sound of its own.
  public private(set) var playing = false
  private var stoppedPlaying = -Double.infinity
  private var changed = -Double.infinity
  /// Whether the engine has run on since the last change.
  private var runsOn = false
  private var refusals = 0
  /// The epoch from which a refused `playback` may be tried again.
  private var retryFrom = 0

  public init() {}

  public mutating func setPlaying(_ playing: Bool, at: Double) {
    guard playing != self.playing else { return }
    self.playing = playing
    if !playing { stoppedPlaying = at }
  }

  /// The mode to record in at [at], for an engine about to start.
  public func wanted(at: Double) -> SessionMode {
    if playing { return Epoch.index(elapsed: at) >= retryFrom ? .playback : mode }
    return at >= stoppedPlaying + Self.release ? .measurement : mode
  }

  /// Whether the running engine should change mode at [at] but the app is
  /// not [inFront] and the engine might stop.
  public func waits(at: Double, inFront: Bool) -> Bool {
    wanted(at: at) != mode && !inFront && !(runsOn && settled(at: at))
  }

  /// The mode to change to at [at] under the running engine, if any.
  public func due(at: Double, inFront: Bool) -> SessionMode? {
    let wanted = wanted(at: at)
    return wanted == mode || waits(at: at, inFront: inFront) ? nil : wanted
  }

  /// The session changed to [mode] under the running engine.
  public mutating func change(to mode: SessionMode, at: Double) {
    self.mode = mode
    changed = at
    runsOn = true
  }

  /// The engine stopped by itself, or fell silent.
  public mutating func stopped() { runsOn = false }

  /// A new engine started in [mode].
  public mutating func started(in mode: SessionMode) { self.mode = mode }

  /// `playback` was refused, or no engine started in it; the session is in
  /// `measurement`.
  public mutating func refused(at: Double) {
    mode = .measurement
    retryFrom = Epoch.index(elapsed: at) + (1 << refusals)
    refusals += 1
  }

  public func cuts(at: Double) -> Bool {
    mode == .measurement && !playing && settled(at: at)
  }

  private func settled(at: Double) -> Bool { at >= changed + Self.settle }
}
