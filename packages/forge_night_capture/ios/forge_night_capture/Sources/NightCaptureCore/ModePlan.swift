/// The mode of the night's play-and-record audio session. `measurement`
/// records the microphone as it is but plays the app's own sounds far
/// below their level; `playback` (the system's default mode) plays them as
/// loud as without a recording, and records through its input processing.
public enum SessionMode: String {
  case measurement, playback

  var other: SessionMode { self == .measurement ? .playback : .measurement }
}

/// Which mode the session should be in: `playback` while the app plays a
/// sound of its own, `measurement` the rest of the night. Times are
/// seconds from the session's start.
///
/// The recording comes first. An engine that a change stops is built
/// again, which iOS may refuse in the background, and a night without its
/// microphone is suspended, its alarm with it. So:
///
/// - Behind (locked, or another app in front) the mode changes only in a
///   direction proven on the present audio route: a change after which the
///   microphone was heard for [settle]. Each change is on trial until
///   then, and a trial the engine stops in proves nothing. A pause forgets
///   every proof; a route change needs its own.
/// - Unproven, the session stays in the mode it has: a sound started
///   behind plays quietly, and after one the night records on in
///   `playback`, where loud stretches are cut all the same.
/// - To have both proofs before the phone locks, the session is taken
///   through both directions right after the start ([probing]), and again
///   when the app comes to the front with one missing and nothing playing,
///   until changes have stopped the engine twice on that route.
/// - Sounds that stop change it only [release] later, so quick taps on play
///   and pause make one change.
/// - A mode refused is tried again one epoch later, then every second one.
public struct ModePlan {
  public static let release = 3.0
  public static let settle = 1.0

  /// What the microphone was heard after, for [settle].
  public enum Trial: Equatable {
    /// An engine's start.
    case start
    /// A change of mode under a running engine.
    case change
  }

  private struct Proof: Hashable {
    let mode: SessionMode
    let route: String
  }

  /// The mode the session is in.
  public private(set) var mode = SessionMode.playback
  /// Whether the app plays a sound of its own.
  public private(set) var playing = false
  /// Whether the session is being taken through the changes not proven.
  public private(set) var probing = true
  private var stoppedPlaying = -Double.infinity
  private var trial: (kind: Trial, at: Double)?
  private var route = ""
  /// The modes the session changed to with the microphone running on.
  private var proofs: Set<Proof> = []
  /// How many changes stopped the engine, by route.
  private var stops: [String: Int] = [:]
  /// The mode last refused, how often in a row, and the epoch from which
  /// it may be tried again.
  private var refusal: (mode: SessionMode, times: Int, until: Int)?

  public init() {}

  public mutating func setPlaying(_ playing: Bool, at: Double) {
    guard playing != self.playing else { return }
    self.playing = playing
    if !playing { stoppedPlaying = at }
  }

  /// The mode to record in at [at], for an engine about to start.
  public func wanted(at: Double) -> SessionMode {
    let released = !playing && at >= stoppedPlaying + Self.release
    let wanted = playing ? .playback : released ? .measurement : mode
    if let refusal, refusal.mode == wanted, Epoch.index(elapsed: at) < refusal.until { return mode }
    return wanted
  }

  /// The mode to change to at [at] under the running engine, if any.
  public func due(at: Double, inFront: Bool) -> SessionMode? {
    if probing && inFront { return trial == nil ? mode.other : nil }
    let wanted = wanted(at: at)
    guard wanted != mode else { return nil }
    // A sound started in front is not left quiet for a trial's length.
    if inFront && wanted == .playback { return wanted }
    return trial == nil && (inFront || proven(wanted)) ? wanted : nil
  }

  /// Whether the mode wanted at [at] waits for the app to be in front.
  public func waits(at: Double, inFront: Bool) -> Bool {
    let wanted = wanted(at: at)
    return !inFront && wanted != mode && trial == nil && !proven(wanted)
  }

  /// Whether loud stretches are cut at [at]: not in the app's own sounds,
  /// nor around a change.
  public func cuts(at: Double) -> Bool {
    !playing && !probing && trial == nil && at >= stoppedPlaying + Self.release
  }

  /// The session changed to [mode] under the running engine.
  public mutating func change(to mode: SessionMode, at: Double) {
    self.mode = mode
    proofs.remove(Proof(mode: mode, route: route))
    trial = (.change, at)
  }

  /// A new engine started in [mode].
  public mutating func started(in mode: SessionMode, at: Double) {
    self.mode = mode
    trial = (.start, at)
  }

  /// The microphone was heard up to [at]; the trial that ended, if any.
  public mutating func heard(to at: Double) -> Trial? {
    guard let trial, at >= trial.at + Self.settle else { return nil }
    self.trial = nil
    if trial.kind == .change { proofs.insert(Proof(mode: mode, route: route)) }
    if refusal?.mode == mode { refusal = nil }
    if allProven { probing = false }
    return trial.kind
  }

  /// The engine stopped by itself or fell silent. Outside a change's trial
  /// that says nothing about changes.
  public mutating func stopped() {
    guard trial?.kind == .change else { return }
    stops[route, default: 0] += 1
    trial = nil
    probing = false
  }

  /// The recording paused: nothing is known of the engine that follows.
  public mutating func paused() {
    trial = nil
    probing = false
    proofs = []
  }

  /// The session refused to change to [mode], or no engine started in it.
  public mutating func refused(_ mode: SessionMode, at: Double) {
    let times = refusal?.mode == mode ? refusal!.times + 1 : 1
    refusal = (mode, times, Epoch.index(elapsed: at) + min(times, 2))
    probing = false
  }

  /// The audio goes through [route] now; whether that is another one. A
  /// change on trial meanwhile proves nothing for it.
  public mutating func routed(to route: String) -> Bool {
    guard route != self.route else { return false }
    self.route = route
    if let trial { self.trial = (.start, trial.at) }
    return true
  }

  /// The app is in front: tries what is not proven, unless a sound plays,
  /// which that would make quiet for a moment.
  public mutating func probe() {
    if !playing { probing = !allProven && stops[route, default: 0] < 2 }
  }

  /// The app is about to leave the front: a probe that made a sound quiet
  /// is over, so the change back is due while it still is in front.
  public mutating func leave() { probing = false }

  private func proven(_ mode: SessionMode) -> Bool {
    proofs.contains(Proof(mode: mode, route: route))
  }

  private var allProven: Bool { proven(.measurement) && proven(.playback) }
}
