import AVFoundation
import CoreMedia
import CoreMotion
import Foundation
import NightCaptureCore
import SoundAnalysis
import os

enum CaptureError: Error {
  case alreadyRunning
  case microphoneDenied
  case audioUnavailable(String)

  /// The code Dart's `NightCaptureException` carries.
  var code: String {
    switch self {
    case .alreadyRunning: "alreadyRunning"
    case .microphoneDenied: "microphoneDenied"
    case .audioUnavailable: "audioUnavailable"
    }
  }

  var message: String {
    switch self {
    case .alreadyRunning: "A session is already running"
    case .microphoneDenied: "Microphone access is not granted"
    case .audioUnavailable(let reason): reason
    }
  }
}

struct Battery {
  let level: Double?
  let charging: Bool?
}

let log = Logger(subsystem: "forge_night_capture", category: "session")

/// One night: the microphone and the accelerometer from [start] to
/// [stop], written to its night log. Every method but `init` runs on
/// [queue], where the tap's buffers, the motion samples, the classifier's
/// results and the epoch timer all arrive, so the state needs no lock.
///
/// The engine stopping (a route change such as headphones connecting, or
/// the media services resetting) is restarted at once, before the app can
/// be suspended, and retried a few times. Only if that fails, or in an
/// interruption (a call, another app's audio), capture pauses: it resumes
/// when the interruption ends, and every epoch boundary tries too. In the
/// background nothing may run to try, so a pause no interruption's end
/// follows can last until the app is opened. A pause costs the epochs it
/// touched, written as a gap.
final class NightSession {
  static let clipLimit = 30
  static let clipBefore = 3.0
  static let clipAfter = 12.0
  static let restartRetries = 3
  static let restartWait = 0.5

  let queue: DispatchQueue
  let startedAt: Date
  let logURL: URL
  private let folder: URL
  private let base: String
  /// Asked to end the session for the 14-hour limit; it reads the battery
  /// on the main thread and calls [stop].
  private let onLimit: () -> Void

  private(set) var running = false
  private(set) var epochsWritten = 0
  private(set) var lastWrite: Date?
  private(set) var eventsWritten = 0
  private(set) var clipsStarted = 0
  var paused: Bool { ledger.paused }

  private var file: FileHandle?
  private var engine: AVAudioEngine?
  private var analyzer: SNAudioStreamAnalyzer?
  private var resultsObserver: ResultsObserver?
  private let analysisQueue = DispatchQueue(label: "forge_night_capture.analysis")
  private let motion = CMMotionManager()
  private let motionQueue = OperationQueue()
  private var timer: DispatchSourceTimer?
  private var observers: [NSObjectProtocol] = []
  private var engineObserver: NSObjectProtocol?
  /// Each engine's number: its tap buffers, classifier results and
  /// notifications that arrive after it was replaced are dropped.
  private var generation = 0

  private var builder = EpochBuilder()
  private var floor = NoiseFloor()
  private var detector = EventDetector()
  private var ledger = EpochLedger()
  private var pending: [String] = []
  /// The boundary the timer waits for: epoch `nextBoundary - 1` is running.
  private var nextBoundary = 1

  /// Seconds from [startedAt] of the first buffer since the engine started,
  /// and the frames heard since.
  private var anchor = 0.0
  private var frames: Int64 = 0
  private var sampleRate = 0.0
  /// Mono samples at [sampleRate], as clips and the classifier take them.
  private var mono: AVAudioFormat?
  private var ring = AudioRing(capacity: 0)
  private var gate = ClassifierGate()
  private var timeline = AnalyzerTimeline(sampleRate: 1)

  private var clip: ClipWriter?
  private var clipOwner: Int?
  private var clipSeconds = 0.0
  private var clipOf: [Int: String] = [:]

  init(folder: URL, queue: DispatchQueue, onLimit: @escaping () -> Void) {
    self.folder = folder
    self.queue = queue
    self.onLimit = onLimit
    startedAt = Date()
    base = NightLog.baseName(startedAt: startedAt)
    logURL = folder.appendingPathComponent(NightLog.logName(base: base))
    motionQueue.maxConcurrentOperationCount = 1
    motionQueue.underlyingQueue = queue
  }

  // MARK: Start and stop

  /// On any failure nothing is left behind: no log, no active audio
  /// session.
  func start(battery: Battery) throws {
    dispatchPrecondition(condition: .onQueue(queue))
    do {
      try FileManager.default.createDirectory(
        at: folder, withIntermediateDirectories: true, attributes: Self.protection)
      try Self.excludeFromBackup(folder)
    } catch {
      throw CaptureError.audioUnavailable("Folder not created: \(error.localizedDescription)")
    }
    guard
      FileManager.default.createFile(atPath: logURL.path, contents: nil, attributes: Self.protection)
    else { throw CaptureError.audioUnavailable("Log not created at \(logURL.path)") }
    do {
      try Self.excludeFromBackup(logURL)
      file = try FileHandle(forWritingTo: logURL)
      try append(
        NightLog.start(
          startedAt: startedAt, device: Self.deviceModel, battery: battery.level,
          charging: battery.charging))
      try configureAudioSession()
      try startEngine()
    } catch {
      stopEngine()
      try? file?.close()
      file = nil
      try? FileManager.default.removeItem(at: logURL)
      try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
      throw CaptureError.audioUnavailable("Not started: \(error.localizedDescription)")
    }
    running = true
    startMotion()
    observe()
    let timer = DispatchSource.makeTimerSource(queue: queue)
    timer.setEventHandler { [weak self] in self?.tick() }
    self.timer = timer
    scheduleTick()
    timer.resume()
  }

  func stop(reason: NightLog.EndReason, battery: Battery) {
    dispatchPrecondition(condition: .onQueue(queue))
    guard running else { return }
    if !ledger.paused { handle(detector.finish(at: elapsed)) }
    finishClip()
    flush()
    let end = ledger.end(current: nextBoundary - 1)
    if let gap = end.gap { write(NightLog.gap(fromI: gap.fromI, toI: gap.toI)) }
    write(
      NightLog.end(
        i: end.i, reason: reason, at: Date(), battery: battery.level,
        charging: battery.charging))
    running = false
    timer?.cancel()
    timer = nil
    motion.stopAccelerometerUpdates()
    for observer in observers { NotificationCenter.default.removeObserver(observer) }
    observers = []
    stopEngine()
    try? file?.close()
    file = nil
    try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
  }

  // MARK: Epochs

  private var elapsed: TimeInterval { Date().timeIntervalSince(startedAt) }

  private func startMotion() {
    guard motion.isAccelerometerAvailable else {
      log.error("No accelerometer: activity stays 0")
      return
    }
    motion.accelerometerUpdateInterval = 1.0 / 25
    motion.startAccelerometerUpdates(to: motionQueue) { [weak self] data, _ in
      guard let self, let a = data?.acceleration, self.running else { return }
      self.builder.addAcceleration(x: a.x, y: a.y, z: a.z)
    }
  }

  private func scheduleTick() {
    let at = startedAt.addingTimeInterval(Double(nextBoundary * NightLog.epochSeconds))
    timer?.schedule(
      wallDeadline: .now() + max(0, at.timeIntervalSinceNow), leeway: .milliseconds(200))
  }

  private func tick() {
    guard running else { return }
    let ended = nextBoundary - 1
    if ledger.counts(ended) {
      let epoch = builder.take(i: ended)
      floor.add(levelMean: epoch.levelMean)
      pending.append(epoch.line)
      if pending.count == 2 { flush() }
    } else {
      builder.discard()
    }
    nextBoundary += 1
    if ledger.paused { resume() }
    if nextBoundary - 1 >= NightLog.limitEpochs {
      onLimit()
      return
    }
    scheduleTick()
  }

  // MARK: Audio

  private func configureAudioSession() throws {
    let session = AVAudioSession.sharedInstance()
    try session.setCategory(
      .playAndRecord, mode: .measurement, options: [.mixWithOthers, .defaultToSpeaker])
    // An incoming call's ringing does not interrupt; answering it does.
    try session.setPrefersNoInterruptionsFromSystemAlerts(true)
    try session.setActive(true)
  }

  private func startEngine() throws {
    let engine = AVAudioEngine()
    let input = engine.inputNode
    let format = input.outputFormat(forBus: 0)
    guard format.sampleRate > 0, format.channelCount > 0,
      let mono = AVAudioFormat(
        commonFormat: .pcmFormatFloat32, sampleRate: format.sampleRate, channels: 1,
        interleaved: false)
    else {
      throw CaptureError.audioUnavailable("No microphone input")
    }
    sampleRate = format.sampleRate
    self.mono = mono
    ring = AudioRing(capacity: Int(format.sampleRate * Self.clipBefore))
    gate = ClassifierGate()
    timeline = AnalyzerTimeline(sampleRate: format.sampleRate)
    generation += 1
    let current = generation
    startAnalyzer(format: mono, generation: current)
    input.installTap(onBus: 0, bufferSize: 4800, format: format) { [weak self] buffer, _ in
      guard let self else { return }
      self.queue.async {
        guard current == self.generation else { return }
        self.process(buffer)
      }
    }
    engine.prepare()
    try engine.start()
    self.engine = engine
    anchor = elapsed
    frames = 0
    engineObserver = NotificationCenter.default.addObserver(
      forName: .AVAudioEngineConfigurationChange, object: engine, queue: nil
    ) { [weak self] _ in
      guard let self else { return }
      self.queue.async {
        guard current == self.generation else { return }
        self.restart()
      }
    }
  }

  private func stopEngine() {
    generation += 1
    if let engineObserver { NotificationCenter.default.removeObserver(engineObserver) }
    engineObserver = nil
    engine?.inputNode.removeTap(onBus: 0)
    engine?.stop()
    engine = nil
    analyzer = nil
    resultsObserver = nil
  }

  /// Without the classifier the night goes on with levels and noise events.
  private func startAnalyzer(format: AVAudioFormat, generation current: Int) {
    do {
      let analyzer = SNAudioStreamAnalyzer(format: format)
      let observer = ResultsObserver { [weak self] confidences, from, to in
        guard let self else { return }
        self.queue.async {
          guard self.running, !self.ledger.paused, current == self.generation else { return }
          let at = self.timeline.sessionTime(analyzerSeconds: from)
          self.handle(self.detector.classification(confidences, from: at, to: at + to - from))
        }
      }
      try analyzer.add(
        SNClassifySoundRequest(classifierIdentifier: .version1), withObserver: observer)
      self.analyzer = analyzer
      resultsObserver = observer
    } catch {
      log.error("Classifier not started: \(error.localizedDescription)")
    }
  }

  private func process(_ buffer: AVAudioPCMBuffer) {
    guard running, !ledger.paused, let data = buffer.floatChannelData else { return }
    let count = Int(buffer.frameLength)
    let samples = UnsafeBufferPointer(start: data[0], count: count)
    let meanSquare = Level.meanSquare(samples)
    let level = Level.decibels(meanSquare: meanSquare)
    let at = anchor + Double(frames) / sampleRate
    let duration = Double(count) / sampleRate
    frames += Int64(count)
    builder.addBuffer(meanSquare: meanSquare)
    let floorNow = floor.value
    handle(detector.level(level, floor: floorNow, at: at, duration: duration))
    if let clip {
      do {
        try clip.write(samples)
      } catch {
        log.error("Clip not written: \(error.localizedDescription)")
      }
      clipSeconds += duration
      if clipSeconds >= Self.clipAfter { finishClip() }
    }
    if analyzer != nil {
      switch gate.next(level: level, floor: floorNow, duration: duration) {
      case .skip:
        break
      case .open:
        let kept = ring.samples
        let preRoll = kept.suffix(timeline.preRollCount(before: at, available: kept.count))
        analyze(preRoll, at: at - Double(preRoll.count) / sampleRate)
        analyze(samples, at: at)
      case .feed:
        analyze(samples, at: at)
      }
    }
    ring.append(samples)
  }

  /// Feeds the classifier as one contiguous stream of its own frames.
  private func analyze<C: Collection>(_ samples: C, at: Double) where C.Element == Float {
    guard let analyzer, let mono, !samples.isEmpty,
      let buffer = AVAudioPCMBuffer(pcmFormat: mono, frameCapacity: AVAudioFrameCount(samples.count))
    else { return }
    let channel = buffer.floatChannelData![0]
    for (index, sample) in samples.enumerated() { channel[index] = sample }
    buffer.frameLength = AVAudioFrameCount(samples.count)
    let position = AVAudioFramePosition(timeline.frames)
    timeline.feed(count: samples.count, at: at)
    analysisQueue.async { analyzer.analyze(buffer, atAudioFramePosition: position) }
  }

  // MARK: Events and clips

  private func handle(_ outputs: [DetectorOutput]) {
    for output in outputs {
      switch output {
      case .started(let id):
        if clip == nil && clipsStarted < Self.clipLimit { startClip(for: id) }
      case .handedOver(let from, let to):
        if let name = clipOf.removeValue(forKey: from) { clipOf[to] = name }
        if clipOwner == from { clipOwner = to }
      case .ended(let id, let event):
        let name = clipOf.removeValue(forKey: id)
        if clipOwner == id { finishClip() }
        write(NightLog.event(event, clip: name))
        eventsWritten += 1
      }
    }
  }

  private func startClip(for id: Int) {
    let name = NightLog.clipName(base: base, number: clipsStarted + 1)
    let url = folder.appendingPathComponent(name)
    do {
      let writer = try ClipWriter(url: url, sampleRate: sampleRate)
      try FileManager.default.setAttributes(Self.protection, ofItemAtPath: url.path)
      try Self.excludeFromBackup(url)
      try writer.write(ring.samples)
      clip = writer
    } catch {
      log.error("Clip not started: \(error.localizedDescription)")
      return
    }
    clipsStarted += 1
    clipOwner = id
    clipSeconds = 0
    clipOf[id] = name
  }

  private func finishClip() {
    clip?.close()
    clip = nil
    clipOwner = nil
  }

  // MARK: Interruptions

  private func observe() {
    let center = NotificationCenter.default
    observers = [
      center.addObserver(
        forName: AVAudioSession.interruptionNotification, object: nil, queue: nil
      ) { [weak self] notification in
        guard let self,
          let raw = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
          let type = AVAudioSession.InterruptionType(rawValue: raw)
        else { return }
        self.queue.async {
          switch type {
          case .began: self.pause()
          // With or without `shouldResume`: the night goes on.
          case .ended: self.resume()
          @unknown default: break
          }
        }
      },
      center.addObserver(
        forName: AVAudioSession.mediaServicesWereResetNotification, object: nil, queue: nil
      ) { [weak self] _ in
        guard let self else { return }
        self.queue.async { self.restart() }
      },
    ]
  }

  /// The engine stopped (its configuration changed, or the media services
  /// reset): build it again at once. Open events and the epoch go on;
  /// a clip ends, as the input's format may have changed.
  private func restart(retry: Int = 0) {
    guard running else { return }
    if ledger.paused {
      resume()
      return
    }
    finishClip()
    stopEngine()
    do {
      try configureAudioSession()
      try startEngine()
    } catch {
      log.error("Not restarted (retry \(retry)): \(error.localizedDescription)")
      guard retry < Self.restartRetries else { return pause() }
      queue.asyncAfter(deadline: .now() + Self.restartWait) { [weak self] in
        self?.restart(retry: retry + 1)
      }
    }
  }

  private func pause() {
    guard running, !ledger.paused else { return }
    ledger.pause(current: nextBoundary - 1)
    handle(detector.finish(at: elapsed))
    finishClip()
    flush()
    stopEngine()
  }

  private func resume() {
    guard running, ledger.paused else { return }
    do {
      try configureAudioSession()
      try startEngine()
    } catch {
      log.error("Not resumed: \(error.localizedDescription)")
      stopEngine()
      return
    }
    if let gap = ledger.resume(current: nextBoundary - 1) {
      write(NightLog.gap(fromI: gap.fromI, toI: gap.toI))
    }
  }

  // MARK: Files

  private func flush() {
    guard !pending.isEmpty else { return }
    write(pending.joined())
    epochsWritten += pending.count
    pending = []
  }

  private func write(_ text: String) {
    do {
      try append(text)
    } catch {
      log.error("Log not written: \(error.localizedDescription)")
    }
  }

  private func append(_ text: String) throws {
    guard let file else { return }
    try file.seekToEnd()
    try file.write(contentsOf: Data(text.utf8))
    try file.synchronize()
    lastWrite = Date()
  }

  /// Writable while the phone is locked, once it was unlocked after boot.
  private static let protection: [FileAttributeKey: Any] = [
    .protectionKey: FileProtectionType.completeUntilFirstUserAuthentication
  ]

  private static func excludeFromBackup(_ url: URL) throws {
    var url = url
    var values = URLResourceValues()
    values.isExcludedFromBackup = true
    try url.setResourceValues(values)
  }

  private static let deviceModel: String = {
    var system = utsname()
    uname(&system)
    return withUnsafeBytes(of: &system.machine) { bytes in
      String(decoding: bytes.prefix { $0 != 0 }, as: UTF8.self)
    }
  }()
}

/// Passes each classification result on as label confidences and its
/// time range in seconds of the stream the analyzer was fed.
final class ResultsObserver: NSObject, SNResultsObserving {
  private let onResult: ([String: Double], Double, Double) -> Void

  init(onResult: @escaping ([String: Double], Double, Double) -> Void) {
    self.onResult = onResult
  }

  func request(_ request: SNRequest, didProduce result: SNResult) {
    guard let result = result as? SNClassificationResult else { return }
    var confidences: [String: Double] = [:]
    for classification in result.classifications {
      confidences[classification.identifier] = classification.confidence
    }
    let range = result.timeRange
    onResult(confidences, range.start.seconds, CMTimeRangeGetEnd(range).seconds)
  }

  func request(_ request: SNRequest, didFailWithError error: Error) {
    log.error("Classifier failed: \(error.localizedDescription)")
  }
}
