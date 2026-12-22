public enum SessionOption {
  case mixWithOthers, defaultToSpeaker
}

/// The one call by which a night sets the audio session.
public protocol RecordingSession {
  func setPlayAndRecord(_ mode: SessionMode, options: Set<SessionOption>) throws
}

extension RecordingSession {
  /// Puts the session in [mode], at the start and at every change. Always
  /// with its options: a mode set alone drops `defaultToSpeaker`, and the
  /// next route change could send the app's sounds to the receiver.
  public func record(in mode: SessionMode) throws {
    try setPlayAndRecord(mode, options: [.mixWithOthers, .defaultToSpeaker])
  }
}
