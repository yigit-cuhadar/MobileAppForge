import AVFoundation
import NightCaptureCore
import UIKit

/// The process's one session. It lives here, not in the Flutter engine, so
/// it keeps running and writing without Dart. The session is only touched
/// on `queue`; the morning passes' bookkeeping only on the main thread.
///
/// A night ends in two steps: capture stops at once (the `stop` line), then
/// the morning pass classifies its sounds and writes `end`. The pass needs
/// the GPU, which iOS refuses in the background, so it runs only while the
/// app is active, under a background task for the moments after the user
/// locks the phone, and stops between chunks when the app leaves the
/// foreground, to go on when it is active again.
final class NightCapture: @unchecked Sendable {
  static let shared = NightCapture()

  private let queue = DispatchQueue(label: "forge_night_capture.session")
  /// The running session, or the last one, for its status.
  private var session: NightSession?
  /// The logs whose morning pass runs or waits, with what waits for it to
  /// end: a session's stop, or recovery's classify.
  @MainActor private var finishing: [String: [() -> Void]] = [:]
  /// The foreground listening, while Dart listens.
  @MainActor private var listener: LiveListener?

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

  /// Starts a session writing into [folder]; the log's path. Refused while
  /// a morning pass runs, recovery's included, and while listening.
  @MainActor func start(folder: String) throws -> String {
    guard Self.microphoneGranted else { throw CaptureError.microphoneDenied }
    guard finishing.isEmpty, listener == nil else { throw CaptureError.alreadyRunning }
    let battery = Self.battery()
    return try queue.sync {
      if session?.running == true { throw CaptureError.alreadyRunning }
      let session = NightSession(
        folder: URL(fileURLWithPath: folder, isDirectory: true), queue: queue
      ) { [weak self] in self?.endForLimit() }
      try session.start(battery: battery)
      self.session = session
      return session.logURL.path
    }
  }

  /// Ends the night; [done] runs on the main thread once it is complete,
  /// after its morning pass. A second stop meanwhile waits for the same.
  @MainActor func stop(_ done: @escaping () -> Void) {
    let battery = Self.battery()
    queue.async { [self] in
      let path = session?.logURL.path
      let ended = session?.running == true
      if ended { session?.endCapture(reason: .stopped, battery: battery) }
      DispatchQueue.main.async {
        MainActor.assumeIsolated {
          if let path, ended || self.finishing[path] != nil {
            self.finish(path, writeEnd: true, done)
          } else {
            done()
          }
        }
      }
    }
  }

  /// Starts listening in the foreground ([LiveListener]). Refused while a
  /// night records or finishes, and while already listening.
  @MainActor func listen(
    emit: @escaping (_ level: Double, _ kind: SoundKind?) -> Void,
    failed: @escaping (CaptureError) -> Void
  ) throws {
    guard Self.microphoneGranted else { throw CaptureError.microphoneDenied }
    let recording = queue.sync { session?.running == true }
    guard finishing.isEmpty, listener == nil, !recording else {
      throw CaptureError.alreadyRunning
    }
    let listener = LiveListener(emit: emit) { [weak self] error in
      self?.listener = nil
      failed(error)
    }
    try listener.start()
    self.listener = listener
  }

  /// Stops listening, if it listens.
  @MainActor func stopListening() {
    listener?.stop()
    listener = nil
  }

  /// Mutes or unmutes the running session's sound cutting; without one,
  /// nothing.
  @MainActor func setSoundsMuted(_ muted: Bool) {
    queue.sync { session?.setSoundsMuted(muted) }
  }

  /// The morning pass over a log no session writes (one a killed app
  /// left), without its `end` line, which recovery writes.
  @MainActor func classify(logPath: String, done: @escaping () -> Void) {
    finish(logPath, writeEnd: false, done)
  }

  /// For the method channel: nulls as NSNull, times in milliseconds since
  /// the epoch.
  @MainActor func status() -> [String: Any] {
    let finishing = !finishing.isEmpty
    return queue.sync {
      guard let session else { return ["running": false, "finishing": finishing] }
      return [
        "running": session.running,
        "finishing": finishing,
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
      queue.async { [self] in
        guard let session, session.running else { return }
        session.endCapture(reason: .limit, battery: battery)
        let path = session.logURL.path
        DispatchQueue.main.async {
          MainActor.assumeIsolated { self.finish(path, writeEnd: true) {} }
        }
      }
    }
  }

  // MARK: Morning pass

  @MainActor private func finish(_ path: String, writeEnd: Bool, _ done: @escaping () -> Void) {
    if finishing[path] != nil {
      finishing[path]!.append(done)
      return
    }
    finishing[path] = [done]
    runPass(path, writeEnd: writeEnd)
  }

  /// Runs the pass while the app is active, else once it becomes active.
  @MainActor private func runPass(_ path: String, writeEnd: Bool) {
    let app = UIApplication.shared
    guard app.applicationState == .active else {
      let waiting = Waiting()
      waiting.token = NotificationCenter.default.addObserver(
        forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main
      ) { [weak self] _ in
        if let token = waiting.token { NotificationCenter.default.removeObserver(token) }
        waiting.token = nil
        MainActor.assumeIsolated { self?.runPass(path, writeEnd: writeEnd) }
      }
      return
    }
    let task = BackgroundTask(app)
    DispatchQueue.global(qos: .userInitiated).async {
      let url = URL(fileURLWithPath: path)
      var complete = true
      do {
        complete = try Morning.run(
          logURL: url, classifier: AppleSoundClassifier(), keepGoing: Self.isActive
        ) { file, error in
          log.error("Not classified \(file): \(error.localizedDescription)")
        }
      } catch {
        log.error("Morning pass failed: \(error.localizedDescription)")
      }
      if complete && writeEnd {
        do {
          try Morning.end(logURL: url)
        } catch {
          log.error("End not written: \(error.localizedDescription)")
        }
      }
      DispatchQueue.main.async {
        MainActor.assumeIsolated {
          task.end()
          guard complete else { return self.runPass(path, writeEnd: writeEnd) }
          for done in self.finishing.removeValue(forKey: path) ?? [] { done() }
        }
      }
    }
  }

  private static func isActive() -> Bool {
    DispatchQueue.main.sync {
      MainActor.assumeIsolated { UIApplication.shared.applicationState == .active }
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

/// The observer of one wait for the app to become active.
private final class Waiting: @unchecked Sendable {
  var token: NSObjectProtocol?
}

/// The ~30 s iOS grants after the app leaves the foreground, so a pass
/// started just before the phone locks can finish.
@MainActor private final class BackgroundTask {
  private let app: UIApplication
  private var id = UIBackgroundTaskIdentifier.invalid

  init(_ app: UIApplication) {
    self.app = app
    id = app.beginBackgroundTask(withName: "forge_night_capture.morning") { [weak self] in
      MainActor.assumeIsolated { self?.end() }
    }
  }

  func end() {
    guard id != .invalid else { return }
    app.endBackgroundTask(id)
    id = .invalid
  }
}
