import AVFoundation
import NightCaptureCore
import SoundAnalysis
import UIKit

/// The foreground listening of Dart's `NightCapture.listen`: about four
/// times a second, the level heard since the last time and the kind the
/// classifier last recognised. Its own play-and-record session lets
/// haptics and system sounds play while it records; [stop] gives back the
/// session [start] found.
///
/// The classifier needs the app in the foreground, so the engine stops
/// when the app leaves it and starts again when it is active; an
/// interruption, a route change or a media services reset starts it again
/// the same way. A start that fails then ends the listening ([failed]).
@MainActor final class LiveListener {
  nonisolated static let interval = 0.25

  private let emit: (_ level: Double, _ kind: SoundKind?) -> Void
  private let failed: (CaptureError) -> Void
  private var engine: AVAudioEngine?
  private var analysis: Analysis?
  private var found: SavedAudioSession?
  private var observers: [NSObjectProtocol] = []

  init(
    emit: @escaping (_ level: Double, _ kind: SoundKind?) -> Void,
    failed: @escaping (CaptureError) -> Void
  ) {
    self.emit = emit
    self.failed = failed
  }

  /// On failure nothing is left listening and the session is given back.
  func start() throws {
    found = SavedAudioSession.current()
    do {
      try resume()
    } catch {
      stop()
      throw CaptureError.audioUnavailable("Not listening: \(error.localizedDescription)")
    }
    observe()
  }

  func stop() {
    for observer in observers { NotificationCenter.default.removeObserver(observer) }
    observers = []
    stopEngine()
    found?.restore()
    found = nil
  }

  private func resume() throws {
    let session = AVAudioSession.sharedInstance()
    try session.setCategory(
      .playAndRecord, mode: .measurement, options: [.mixWithOthers, .defaultToSpeaker])
    try session.setAllowHapticsAndSystemSoundsDuringRecording(true)
    try session.setActive(true)
    try startEngine()
  }

  /// After the engine stopped: listens again if the app is active, else
  /// waits for it to be.
  private func restart() {
    stopEngine()
    guard UIApplication.shared.applicationState == .active else { return }
    do {
      try resume()
    } catch {
      stop()
      failed(.audioUnavailable("Listening stopped: \(error.localizedDescription)"))
    }
  }

  private func startEngine() throws {
    let engine = AVAudioEngine()
    let input = engine.inputNode
    let format = input.outputFormat(forBus: 0)
    guard format.sampleRate > 0, format.channelCount > 0 else {
      throw CaptureError.audioUnavailable("No microphone input")
    }
    let analysis = try Analysis(format: format) { [weak self] from, level, kind in
      DispatchQueue.main.async {
        MainActor.assumeIsolated {
          // Dropped once the engine it came from was replaced.
          guard let self, self.analysis === from else { return }
          self.emit(level, kind)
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
    on(UIApplication.didEnterBackgroundNotification) { [weak self] _ in self?.stopEngine() }
    on(UIApplication.didBecomeActiveNotification) { [weak self] _ in
      if self?.engine == nil { self?.restart() }
    }
    on(AVAudioSession.interruptionNotification) { [weak self] notification in
      guard let raw = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
        let type = AVAudioSession.InterruptionType(rawValue: raw)
      else { return }
      switch type {
      case .began: self?.stopEngine()
      case .ended: self?.restart()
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

/// One engine's audio, on [queue]: its level and the classifier's
/// results.
private final class Analysis: NSObject, SNResultsObserving, @unchecked Sendable {
  let queue = DispatchQueue(label: "forge_night_capture.listen")
  private let analyzer: SNAudioStreamAnalyzer
  private let frames: Int
  private let emit: (Analysis, Double, SoundKind?) -> Void

  private var position: AVAudioFramePosition = 0
  private var sum = 0.0
  private var heard = 0
  private var kind: SoundKind?

  init(format: AVAudioFormat, emit: @escaping (Analysis, Double, SoundKind?) -> Void) throws {
    analyzer = SNAudioStreamAnalyzer(format: format)
    frames = max(1, Int(format.sampleRate * LiveListener.interval))
    self.emit = emit
    super.init()
    try analyzer.add(SNClassifySoundRequest(classifierIdentifier: .version1), withObserver: self)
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
    emit(self, Level.decibels(meanSquare: sum / Double(heard)), kind)
    sum = 0
    heard = 0
  }

  func request(_ request: SNRequest, didProduce result: SNResult) {
    guard let result = result as? SNClassificationResult else { return }
    let confidences = Dictionary(
      result.classifications.map { ($0.identifier, $0.confidence) }, uniquingKeysWith: max)
    queue.async { self.kind = SoundKind.recognised(confidences)?.kind }
  }

  func request(_ request: SNRequest, didFailWithError error: Error) {
    log.error("Live classification failed: \(error.localizedDescription)")
    queue.async { self.kind = nil }
  }
}
