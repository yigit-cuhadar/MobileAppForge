import AVFoundation

/// The shared audio session as something of the package found it, to give
/// back when that ends.
struct SavedAudioSession {
  let category: AVAudioSession.Category
  let mode: AVAudioSession.Mode
  let options: AVAudioSession.CategoryOptions
  let noSystemAlerts: Bool
  let hapticsWhileRecording: Bool

  static func current() -> SavedAudioSession {
    let session = AVAudioSession.sharedInstance()
    return SavedAudioSession(
      category: session.category, mode: session.mode, options: session.categoryOptions,
      noSystemAlerts: session.prefersNoInterruptionsFromSystemAlerts,
      hapticsWhileRecording: session.allowHapticsAndSystemSoundsDuringRecording)
  }

  /// Sets the session back. It deactivates only a session the app had not
  /// set (`soloAmbient`), so other apps' audio resumes; one the app had set
  /// may still play (sleep sounds, an alarm), and deactivating would stop
  /// it. Only once the package's engine is off.
  func restore() {
    let session = AVAudioSession.sharedInstance()
    if category == .soloAmbient {
      do {
        try session.setActive(false, options: .notifyOthersOnDeactivation)
      } catch {
        log.error("Session not deactivated: \(error.localizedDescription)")
      }
    }
    do {
      try session.setPrefersNoInterruptionsFromSystemAlerts(noSystemAlerts)
      try session.setAllowHapticsAndSystemSoundsDuringRecording(hapticsWhileRecording)
      try session.setCategory(category, mode: mode, options: options)
    } catch {
      log.error("Session not restored: \(error.localizedDescription)")
    }
  }
}
