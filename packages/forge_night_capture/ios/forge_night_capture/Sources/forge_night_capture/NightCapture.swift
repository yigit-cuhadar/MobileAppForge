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
  /// The night, the morning passes and the listening, which exclude one
  /// another.
  @MainActor private var use = MicrophoneUse()
  /// The logs whose morning pass runs or waits, with what waits for it to
  /// end: a session's stop, or recovery's classify.
  @MainActor private var waiting: [String: [() -> Void]] = [:]
  /// The foreground listening, while Dart listens.
  @MainActor private var listener: LiveListener?
  /// The model the app gave for morning passes; nil for Apple's.
  @MainActor private var soundModel: (id: String, path: String)?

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
    guard use.mayStartNight else { throw CaptureError.alreadyRunning }
    let battery = Self.battery()
    let path = try queue.sync {
      let session = NightSession(
        folder: URL(fileURLWithPath: folder, isDirectory: true), queue: queue
      ) { [weak self] in self?.endForLimit() }
      try session.start(battery: battery)
      self.session = session
      return session.logURL.path
    }
    use.nightStarted()
    return path
  }

  /// Ends the night; [done] runs on the main thread once it is complete,
  /// after its morning pass. A second stop meanwhile waits for the same.
  @MainActor func stop(_ done: @escaping () -> Void) {
    let battery = Self.battery()
    let (path, ended) = queue.sync {
      let ended = session?.running == true
      if ended { session?.endCapture(reason: .stopped, battery: battery) }
      return (session?.logURL.path, ended)
    }
    guard let path, ended || waiting[path] != nil else { return done() }
    if ended { use.nightEnded(log: path) }
    finish(path, writeEnd: true, done)
  }

  /// Starts the foreground listening [id] ([LiveListener]), classifying
  /// with the model the next morning pass would use. Refused while a night
  /// records, any morning pass runs, or another listening is on.
  @MainActor func listen(
    id: String,
    emit: @escaping (_ level: Double, _ kinds: [SoundKind: Double]) -> Void,
    failed: @escaping (CaptureError) -> Void
  ) throws {
    guard Self.microphoneGranted else { throw CaptureError.microphoneDenied }
    guard use.mayListen else { throw CaptureError.alreadyRunning }
    let listener = LiveListener(classifier: Self.classifier(soundModel), emit: emit) {
      [weak self] error in
      guard let self, self.use.stopListening(id: id) else { return }
      self.listener = nil
      failed(error)
    }
    try listener.start()
    use.listened(id: id)
    self.listener = listener
  }

  /// Stops the listening [id]; another id, or none, changes nothing.
  @MainActor func stopListening(id: String) {
    guard use.stopListening(id: id) else { return }
    listener?.stop()
    listener = nil
  }

  /// Stops whatever listening is on, for an engine Dart no longer runs.
  @MainActor func stopAnyListening() {
    if let id = use.listening { stopListening(id: id) }
  }

  /// Mutes or unmutes the running session's sound cutting; without one,
  /// nothing. The main thread does not wait for the change of the audio
  /// session that goes with it: an alarm rings from there.
  @MainActor func setSoundsMuted(_ muted: Bool) {
    queue.async { self.session?.setSoundsMuted(muted) }
  }

  /// The model the next morning passes classify with: a Core ML sound
  /// classifier at [path], recorded on each event as [id]; nil for Apple's
  /// built-in one. A pass already running keeps its model.
  @MainActor func setSoundModel(id: String, path: String) {
    soundModel = (id, path)
  }

  @MainActor func useBuiltInSoundModel() {
    soundModel = nil
  }

  /// The morning pass over a log no session writes (one a killed app
  /// left), without its `end` line, which recovery writes. Refused while
  /// listening.
  @MainActor func classify(logPath: String, done: @escaping () -> Void) throws {
    guard use.classify(log: logPath) else { throw CaptureError.alreadyRunning }
    finish(logPath, writeEnd: false, done)
  }

  /// For the method channel: nulls as NSNull, times in milliseconds since
  /// the epoch.
  @MainActor func status() -> [String: Any] {
    let finishing = !use.finishing.isEmpty
    let listening = use.listening != nil
    return queue.sync {
      guard let session else {
        return ["running": false, "finishing": finishing, "listening": listening]
      }
      return [
        "running": session.running,
        "finishing": finishing,
        "listening": listening,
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
      let path: String? = queue.sync {
        guard let session, session.running else { return nil }
        session.endCapture(reason: .limit, battery: battery)
        return session.logURL.path
      }
      guard let path else { return }
      use.nightEnded(log: path)
      finish(path, writeEnd: true) {}
    }
  }

  // MARK: Morning pass

  @MainActor private func finish(_ path: String, writeEnd: Bool, _ done: @escaping () -> Void) {
    if waiting[path] != nil {
      waiting[path]!.append(done)
      return
    }
    waiting[path] = [done]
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
    let model = soundModel
    DispatchQueue.global(qos: .userInitiated).async {
      let url = URL(fileURLWithPath: path)
      var complete = true
      do {
        complete = try Morning.run(
          logURL: url, classifier: Self.classifier(model), keepGoing: Self.isActive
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
          self.use.finished(log: path)
          for done in self.waiting.removeValue(forKey: path) ?? [] { done() }
        }
      }
    }
  }

  /// The app's model, or Apple's when there is none or it fails to load.
  private static func classifier(_ model: (id: String, path: String)?)
    -> RequestingSoundClassifier
  {
    guard let model else { return AppleSoundClassifier() }
    do {
      return try CoreMLSoundClassifier(model: model.id, path: model.path)
    } catch {
      log.error("Model \(model.id) not loaded: \(error.localizedDescription)")
      return AppleSoundClassifier()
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
