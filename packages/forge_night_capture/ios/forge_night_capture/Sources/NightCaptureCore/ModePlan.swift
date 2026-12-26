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
///   then. One that fails takes the proof back; one cut short by the next
///   change says nothing. A pause forgets every proof; a route needs its
///   own.
/// - Unproven, the session stays in the mode it has: a sound started
///   behind plays quietly, and after one the night records on in
///   `playback`, where loud stretches are cut all the same.
/// - To have both proofs before the phone locks, the session goes to
///   `playback` and back right after the start ([probing]), and again when
///   the app comes to the front with a proof missing and nothing playing,
///   until two such changes failed on that route. The way back comes last,
///   so a night without sounds that is locked meanwhile already is in
///   `measurement`, or is put there while still in front.
/// - Sounds that stop change it only [release] later, so quick taps on play
///   and pause make one change.
/// - A mode refused is tried again one epoch later, then every second one.
public struct ModePlan {
  public static let release = 3.0
  public static let settle = 1.0
  static let patience = 4.0

  public enum Trial: Equatable {
    /// An engine's start.
    case start
    /// A change of mode under a running engine.
    case change
  }

  /// How a trial ended.
  public enum Outcome: Equatable {
    /// The microphone was heard for [settle].
    case heard(Trial)
    /// A change of mode brought nothing but zeros for [patience].
    case zeros
  }

  private struct Proof: Hashable {
    let mode: SessionMode
    let route: String
  }

  /// The mode the session is in.
  public private(set) var mode = SessionMode.measurement
  /// Whether the app plays a sound of its own.
  public private(set) var playing = false
  /// Whether the session is being taken through the changes not proven.
  public private(set) var probing = true
  private var stoppedPlaying = -Double.infinity
  /// [looks]: how many found the microphone still silent.
  private var trial: (kind: Trial, at: Double, looks: Int)?
  private var route = ""
  /// The modes the session changed to with the microphone running on.
  private var proofs: Set<Proof> = []
  /// How many changes stopped the engine, silenced it or came with another
  /// route, by route.
  private var failures: [String: Int] = [:]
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

  /// The mode to try next when no engine starts in [mode]. None behind,
  /// where it is the microphone that iOS refuses: a sound playing would dip
  /// with every try.
  public func fallback(from mode: SessionMode, inFront: Bool) -> SessionMode? {
    mode == .playback && inFront ? .measurement : nil
  }

  /// The mode to change to at [at] under the running engine, if any.
  public func due(at: Double, inFront: Bool) -> SessionMode? {
    if probing && inFront { return trial == nil ? mode.other : nil }
    let wanted = wanted(at: at)
    guard wanted != mode else { return nil }
    // Not after the trial: a sound would be quiet for its length, and the
    // phone may be locked by then.
    if inFront { return wanted }
    return trial == nil && proven(wanted) ? wanted : nil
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
    trial = (.change, at, 0)
  }

  /// A new engine started in [mode].
  public mutating func started(in mode: SessionMode, at: Double) {
    self.mode = mode
    trial = (.start, at, 0)
  }

  /// A buffer came up to [at], [silent] if it holds nothing but zeros; how
  /// the trial ended, if it did now. A change that brings only zeros has
  /// failed, though its engine runs.
  public mutating func heard(to at: Double, silent: Bool) -> Outcome? {
    guard let trial, at >= trial.at + Self.settle else { return nil }
    if silent && trial.kind == .change {
      guard at >= trial.at + Self.patience else { return nil }
      stopped()
      return .zeros
    }
    self.trial = nil
    if trial.kind == .change { proofs.insert(Proof(mode: mode, route: route)) }
    if refusal?.mode == mode { refusal = nil }
    if allProven { probing = false }
    return .heard(trial.kind)
  }

  /// A look at [at], one a second: whether no buffer came since the change
  /// on trial. Only the second look in a row says so: a queue held up lets
  /// the first come before its buffers.
  public mutating func silenced(at: Double) -> Bool {
    guard let trial, trial.kind == .change, at > trial.at + Self.patience else { return false }
    self.trial?.looks += 1
    return trial.looks > 0
  }

  /// The engine stopped by itself or fell silent. Outside a change's trial
  /// that says nothing about changes.
  public mutating func stopped() {
    guard trial?.kind == .change else { return }
    proofs.remove(Proof(mode: mode, route: route))
    failures[route, default: 0] += 1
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
  /// change on trial meanwhile proves nothing for it, and is held against
  /// both, as a route may come and go with the mode.
  public mutating func routed(to route: String) -> Bool {
    guard route != self.route else { return false }
    if let trial, trial.kind == .change {
      failures[self.route, default: 0] += 1
      failures[route, default: 0] += 1
      self.trial = (.start, trial.at, 0)
    }
    self.route = route
    return true
  }

  /// The app is in front: tries what is not proven, unless a sound plays,
  /// which that would make quiet for a moment.
  public mutating func probe() {
    if !playing { probing = !allProven && failures[route, default: 0] < 2 }
  }

  /// The app is about to leave the front: a probe is over, so the mode
  /// wanted is due while it still is in front.
  public mutating func leave() { probing = false }

  private func proven(_ mode: SessionMode) -> Bool {
    proofs.contains(Proof(mode: mode, route: route))
  }

  private var allProven: Bool { proven(.measurement) && proven(.playback) }
}
