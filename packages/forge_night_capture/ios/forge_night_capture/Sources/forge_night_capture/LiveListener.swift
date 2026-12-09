import AVFoundation
import NightCaptureCore
import SoundAnalysis
import UIKit

/// The foreground listening of Dart's `NightCapture.listen`: about three
/// times a second, the level heard since the last time and the kinds the
/// classifier's last result names ([SoundKind.heard]), with the morning
/// pass's classifier. Its own play-and-record session lets haptics and
/// system sounds play while it records; [stop] gives back the session
/// [start] found.
///
/// It listens only in the foreground: the engine stops when the app
/// leaves it and starts again when it is active and no interruption is
/// on; the end of an interruption, a route change or a
/// media services reset starts it again too. A start that still fails
/// after a few retries ends the listening ([failed]).
@MainActor final class LiveListener {
  /// The least time between two moments; tap buffers of about 0.1 s make
  /// it about 0.3 s.
  nonisolated static let interval = 0.25
  static let restartRetries = 3
  static let restartWait = 0.5

  private let classifier: RequestingSoundClassifier
  private let emit: (_ level: Double, _ kinds: [SoundKind: Double]) -> Void
  private let failed: (CaptureError) -> Void
  private var loan = SessionLoan(ListeningSession())
  private var engine: AVAudioEngine?
  private var analysis: Analysis?
  private var observers: [NSObjectProtocol] = []
  private var interrupted = false
  private var stopped = false
  /// Each restart's number: a retry scheduled before a newer restart or a
  /// stop does nothing.
  private var attempt = 0

  init(
    classifier: RequestingSoundClassifier,
    emit: @escaping (_ level: Double, _ kinds: [SoundKind: Double]) -> Void,
    failed: @escaping (CaptureError) -> Void
  ) {
    self.classifier = classifier
    self.emit = emit
    self.failed = failed
  }

  /// On failure nothing is left listening and the session is given back.
  func start() throws {
    do {
      try resume()
    } catch {
      stop()
      throw CaptureError.audioUnavailable("Not listening: \(error.localizedDescription)")
    }
    observe()
  }

  func stop() {
    stopped = true
    attempt += 1
    for observer in observers { NotificationCenter.default.removeObserver(observer) }
    observers = []
    stopEngine()
    loan.giveBack()
  }

  private func resume() throws {
    try loan.borrow()
    try startEngine()
  }

  /// After the engine stopped: listens again if the app is active and no
  /// interruption is on, else waits for that.
  private func restart(retry: Int = 0) {
    if retry == 0 { attempt += 1 }
    let current = attempt
    stopEngine()
    guard !stopped, !interrupted, UIApplication.shared.applicationState == .active else { return }
    do {
      try resume()
    } catch {
      log.error("Listening not restarted (retry \(retry)): \(error.localizedDescription)")
      guard retry < Self.restartRetries else {
        stop()
        return failed(.audioUnavailable("Listening stopped: \(error.localizedDescription)"))
      }
      DispatchQueue.main.asyncAfter(deadline: .now() + Self.restartWait) { [weak self] in
        MainActor.assumeIsolated {
          guard let self, self.attempt == current else { return }
          self.restart(retry: retry + 1)
        }
      }
    }
  }

  private func startEngine() throws {
    let engine = AVAudioEngine()
    let input = engine.inputNode
    let format = input.outputFormat(forBus: 0)
    guard format.sampleRate > 0, format.channelCount > 0 else {
      throw CaptureError.audioUnavailable("No microphone input")
    }
    let analysis = try Analysis(format: format, request: classifier.request()) {
      [weak self] from, level, kinds in
      DispatchQueue.main.async {
        MainActor.assumeIsolated {
          // Dropped once the engine it came from was replaced.
          guard let self, self.analysis === from else { return }
          self.emit(level, kinds)
        }
      }
    }
    input.installTap(onBus: 0, bufferSize: 4800, format: format) { buffer, _ in
      analysis.queue.async { analysis.analyze(buffer) }
    }
    engine.prepare()
    do {
      try engine.start()
    } catch {
      input.removeTap(onBus: 0)
      throw error
    }
    self.engine = engine
    self.analysis = analysis
  }

  private func stopEngine() {
    engine?.inputNode.removeTap(onBus: 0)
    engine?.stop()
    engine = nil
    analysis = nil
  }

  private func observe() {
    let center = NotificationCenter.default
    func on(_ name: Notification.Name, _ act: @escaping @MainActor (Notification) -> Void) {
      observers.append(
        center.addObserver(forName: name, object: nil, queue: .main) { notification in
          MainActor.assumeIsolated { act(notification) }
        })
    }
    on(UIApplication.didEnterBackgroundNotification) { [weak self] _ in
      self?.attempt += 1
      self?.stopEngine()
    }
    on(UIApplication.didBecomeActiveNotification) { [weak self] _ in
      if self?.engine == nil { self?.restart() }
    }
    on(AVAudioSession.interruptionNotification) { [weak self] notification in
      guard let self,
        let raw = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
        let type = AVAudioSession.InterruptionType(rawValue: raw)
      else { return }
      switch type {
      case .began:
        self.interrupted = true
        self.attempt += 1
        self.stopEngine()
      case .ended:
        self.interrupted = false
        self.restart()
      @unknown default: break
      }
    }
    on(.AVAudioEngineConfigurationChange) { [weak self] notification in
      guard let self, notification.object as? AVAudioEngine === self.engine else { return }
      self.restart()
    }
    on(AVAudioSession.mediaServicesWereResetNotification) { [weak self] _ in self?.restart() }
  }
}

/// The listening's play-and-record session: measurement mode as the night
/// uses, so levels compare, and haptics and system sounds allowed while it
/// records.
private struct ListeningSession: AudioSessionControl {
  func current() -> SavedAudioSession { .current() }

  func configure() throws {
    let session = AVAudioSession.sharedInstance()
    try session.setCategory(
      .playAndRecord, mode: .measurement, options: [.mixWithOthers, .defaultToSpeaker])
    try session.setAllowHapticsAndSystemSoundsDuringRecording(true)
    try session.setActive(true)
  }

  func restore(_ saved: SavedAudioSession) { saved.restore() }
}

/// One engine's audio, on [queue]: the mean level of every [interval],
/// and the kinds of the classifier's last result.
private final class Analysis: NSObject, SNResultsObserving, @unchecked Sendable {
  let queue = DispatchQueue(label: "forge_night_capture.listen")
  private let analyzer: SNAudioStreamAnalyzer
  private let frames: Int
  private let emit: (Analysis, Double, [SoundKind: Double]) -> Void

  private var position: AVAudioFramePosition = 0
  private var sum = 0.0
  private var heard = 0
  private var kinds: [SoundKind: Double] = [:]

  init(
    format: AVAudioFormat, request: SNClassifySoundRequest,
    emit: @escaping (Analysis, Double, [SoundKind: Double]) -> Void
  ) throws {
    analyzer = SNAudioStreamAnalyzer(format: format)
    frames = max(1, Int(format.sampleRate * LiveListener.interval))
    self.emit = emit
    super.init()
    try analyzer.add(request, withObserver: self)
  }

  func analyze(_ buffer: AVAudioPCMBuffer) {
    dispatchPrecondition(condition: .onQueue(queue))
    guard let data = buffer.floatChannelData else { return }
    let count = Int(buffer.frameLength)
    analyzer.analyze(buffer, atAudioFramePosition: position)
    position += AVAudioFramePosition(count)
    sum += Level.meanSquare(UnsafeBufferPointer(start: data[0], count: count)) * Double(count)
    heard += count
    guard heard >= frames else { return }
    emit(self, Level.decibels(meanSquare: sum / Double(heard)), kinds)
    sum = 0
    heard = 0
  }

  func request(_ request: SNRequest, didProduce result: SNResult) {
    guard let result = result as? SNClassificationResult else { return }
    let confidences = Dictionary(
      result.classifications.map { ($0.identifier, $0.confidence) }, uniquingKeysWith: max)
    queue.async { self.kinds = SoundKind.heard(confidences) }
  }

  func request(_ request: SNRequest, didFailWithError error: Error) {
    log.error("Live classification failed: \(error.localizedDescription)")
    queue.async { self.kinds = [:] }
  }
}
