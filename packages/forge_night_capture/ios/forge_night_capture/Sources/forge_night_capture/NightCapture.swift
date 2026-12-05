import AVFoundation
import NightCaptureCore
import UIKit

/// The process's one session. It lives here, not in the Flutter engine, so
/// it keeps running and writing without Dart.
/// Its state is only touched on `queue`.
final class NightCapture: @unchecked Sendable {
  static let shared = NightCapture()

  private let queue = DispatchQueue(label: "forge_night_capture.session")
  /// The running session, or the last one, for its status.
  private var session: NightSession?

  static var microphoneGranted: Bool {
    AVAudioApplication.shared.recordPermission == .granted
  }

  static func requestMicrophone(_ done: @escaping (Bool) -> Void) {
    AVAudioApplication.requestRecordPermission { granted in
      DispatchQueue.main.async { done(granted) }
    }
  }

  /// The classifier's labels.
  static func soundLabels() throws -> [String] {
    try AppleSoundClassifier.labels()
  }

  /// The morning pass over a log no session writes (one a killed app
  /// left), off the main thread; [done] gets its failure, if any.
  static func classify(logPath: String, done: @escaping (Error?) -> Void) {
    DispatchQueue.global(qos: .userInitiated).async {
      var failure: Error?
      do {
        try Morning.run(logURL: URL(fileURLWithPath: logPath))
      } catch {
        failure = error
      }
      DispatchQueue.main.async { done(failure) }
    }
  }

  /// Starts a session writing into [folder]; the log's path.
  @MainActor func start(folder: String) throws -> String {
    guard Self.microphoneGranted else { throw CaptureError.microphoneDenied }
    let battery = Self.battery()
    return try queue.sync {
      if session?.running == true || session?.finishing == true {
        throw CaptureError.alreadyRunning
      }
      let session = NightSession(
        folder: URL(fileURLWithPath: folder, isDirectory: true), queue: queue
      ) { [weak self] in self?.endForLimit() }
      try session.start(battery: battery)
      self.session = session
      return session.logURL.path
    }
  }

  /// [done] runs on the main thread once the night is complete, after
  /// its morning pass.
  @MainActor func stop(_ done: @escaping () -> Void) {
    let battery = Self.battery()
    queue.async { [self] in
      guard let session else { return DispatchQueue.main.async(execute: done) }
      session.stop(reason: .stopped, battery: battery) {
        DispatchQueue.main.async(execute: done)
      }
    }
  }

  /// For the method channel: nulls as NSNull, times in milliseconds since
  /// the epoch.
  func status() -> [String: Any] {
    queue.sync {
      guard let session else { return ["running": false] }
      return [
        "running": session.running,
        "finishing": session.finishing,
        "logPath": session.logURL.path,
        "startedAt": Self.milliseconds(session.startedAt),
        "epochs": session.epochsWritten,
        "lastWrite": session.lastWrite.map(Self.milliseconds) ?? NSNull(),
        "sounds": session.soundsWritten,
        "paused": session.paused,
      ]
    }
  }

  private func endForLimit() {
    Task { @MainActor in
      let battery = Self.battery()
      queue.async { self.session?.stop(reason: .limit, battery: battery) {} }
    }
  }

  @MainActor private static func battery() -> Battery {
    let device = UIDevice.current
    device.isBatteryMonitoringEnabled = true
    let level = device.batteryLevel
    let charging: Bool? =
      switch device.batteryState {
      case .charging, .full: true
      case .unplugged: false
      default: nil
      }
    return Battery(level: level < 0 ? nil : Double(level), charging: charging)
  }

  private static func milliseconds(_ date: Date) -> Int {
    Int((date.timeIntervalSince1970 * 1000).rounded())
  }
}
