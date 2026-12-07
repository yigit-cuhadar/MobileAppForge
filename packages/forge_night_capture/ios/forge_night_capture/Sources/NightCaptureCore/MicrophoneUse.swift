/// Who has the microphone and the classifier: a night recording, morning
/// passes (a stopped night's or recovery's), or the foreground listening.
/// Listening excludes all the rest and they exclude it; a night also
/// waits for every morning pass. Changed only on the main thread.
public struct MicrophoneUse {
  public private(set) var recording = false
  public private(set) var finishing: Set<String> = []
  /// The listening's id.
  public private(set) var listening: String?

  public init() {}

  public var mayStartNight: Bool { !recording && finishing.isEmpty && listening == nil }
  public var mayListen: Bool { mayStartNight }

  public mutating func nightStarted() { recording = true }

  /// The night stopped and its log's morning pass begins in the same
  /// step, so nothing starts between the two.
  public mutating func nightEnded(log: String) {
    recording = false
    finishing.insert(log)
  }

  /// A morning pass over [log] begins; refused while listening.
  public mutating func classify(log: String) -> Bool {
    guard listening == nil else { return false }
    finishing.insert(log)
    return true
  }

  public mutating func finished(log: String) { finishing.remove(log) }

  public mutating func listened(id: String) { listening = id }

  /// Whether [id] was the listening, now over; another id changes nothing.
  public mutating func stopListening(id: String) -> Bool {
    guard listening == id else { return false }
    listening = nil
    return true
  }
}
