/// Whether an audio engine still hears the microphone. Times are seconds on
/// the host's clock.
///
/// An engine may stop without a word, or run on without a buffer. One that
/// says it does not run has stopped; one that runs is given [patience], as
/// building an engine again can fail in the background, where a slow one is
/// better than none.
public struct Hearing {
  public static let patience = 4.0
  /// Holes shorter than this are the clocks'.
  static let hole = 0.1

  private var since = 0.0
  private var heardTo: Double?

  public init() {}

  /// A new engine started at [at].
  public mutating func started(at: Double) { since = at }

  /// A buffer from [from] to [to]; how many seconds were missed before it,
  /// 0 if it followed on.
  public mutating func heard(from: Double, to: Double) -> Double {
    defer { heardTo = to }
    guard let heardTo, from - heardTo > Self.hole else { return 0 }
    return from - heardTo
  }

  public func stopped(at: Double, running: Bool) -> Bool {
    !running || at - max(heardTo ?? since, since) > Self.patience
  }
}
