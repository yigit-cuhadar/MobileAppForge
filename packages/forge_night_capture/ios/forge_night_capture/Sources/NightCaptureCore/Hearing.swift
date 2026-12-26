/// What an audio engine hears of the microphone, by its buffers' times in
/// seconds on the host's clock.
///
/// An engine may run on without a buffer. That is told, and the engine left
/// alone: building it again can fail in the background, and the buffers of
/// a queue held up only come late.
public struct Hearing {
  static let patience = 4.0
  /// Holes shorter than this are the clocks'.
  static let hole = 0.1

  private var since = 0.0
  private var heardTo: Double?
  private var told = false

  public init() {}

  /// A new engine started at [at].
  public mutating func started(at: Double) {
    since = at
    told = false
  }

  /// A buffer from [from] to [to]; how many seconds were missed before it,
  /// 0 if it followed on.
  public mutating func heard(from: Double, to: Double) -> Double {
    defer { heardTo = to }
    told = false
    guard let heardTo, from - heardTo > Self.hole else { return 0 }
    return from - heardTo
  }

  /// Whether no buffer came for a while up to [at]; true once until one
  /// does.
  public mutating func fellSilent(at: Double) -> Bool {
    guard !told, at - max(heardTo ?? since, since) > Self.patience else { return false }
    told = true
    return true
  }
}

/// How often an engine that stops is built again at once: [limit] times,
/// each within [lasting] seconds of the stop before. Past that the night
/// pauses, and tries at the end of every epoch.
public struct Rebuilds {
  static let limit = 5
  static let lasting = 60.0

  private var stops = 0
  private var last = -Double.infinity

  public init() {}

  /// An engine stopped at [at]; whether it is built again at once.
  public mutating func atOnce(at: Double) -> Bool {
    stops = at - last < Self.lasting ? stops + 1 : 1
    last = at
    return stops <= Self.limit
  }
}
