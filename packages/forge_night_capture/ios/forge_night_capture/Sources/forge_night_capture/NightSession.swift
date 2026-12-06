import AVFoundation
import CoreMotion
import Foundation
import NightCaptureCore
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
/// [queue], where the tap's buffers, the motion samples and the epoch
/// timer all arrive, so the state needs no lock.
///
/// Overnight it only measures and cuts loud stretches into segment files
/// (`sound` lines); they are classified after the microphone is off.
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
  static let preRollCapacity = 3.0
  static let restartRetries = 3
  static let restartWait = 0.5

  let queue: DispatchQueue
  let startedAt: Date
  let logURL: URL
  private let folder: URL
  private let base: String
  /// Asked to end the session for the 14-hour limit; it reads the battery
  /// on the main thread and calls [endCapture].
  private let onLimit: () -> Void

  private(set) var running = false
  private(set) var epochsWritten = 0
  private(set) var lastWrite: Date?
  private(set) var soundsWritten = 0
  var paused: Bool { ledger.paused }

  private var file: FileHandle?
  private var engine: AVAudioEngine?
  private let motion = CMMotionManager()
  private let motionQueue = OperationQueue()
  private var timer: DispatchSourceTimer?
  private var observers: [NSObjectProtocol] = []
  private var engineObserver: NSObjectProtocol?
  /// Each engine's number: its tap buffers and notifications that arrive
  /// after it was replaced are dropped.
  private var generation = 0

  private var builder = EpochBuilder()
  private var floor = NoiseFloor()
  private var ledger = EpochLedger()
  private var pending: [String] = []
  /// The boundary the timer waits for: epoch `nextBoundary - 1` is running.
  private var nextBoundary = 1

  /// Seconds from [startedAt] of the first buffer since the engine started,
  /// and the frames heard since.
  private var anchor = 0.0
  private var frames: Int64 = 0
  private var sampleRate = 0.0
  private var ring = AudioRing(capacity: 0)
  private var segmenter = Segmenter()
  private var segment: (writer: SegmentWriter, file: String)?
  private var segmentsStarted = 0
  /// The session as the night found it, for [releaseAudioSession].
  private var previousSession = FoundSession<PreviousSession>()

  private struct PreviousSession {
    let category: AVAudioSession.Category
    let mode: AVAudioSession.Mode
    let options: AVAudioSession.CategoryOptions
    let noSystemAlerts: Bool
  }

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
      releaseAudioSession()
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

  /// Ends the capture (a stop, or the 14-hour limit): the open segment
  /// closes, the engine and the audio session go off, and the `stop` line holds what the `end` line will
  /// carry once the morning pass has classified the night (`Finisher`).
  func endCapture(reason: NightLog.EndReason, battery: Battery) {
    dispatchPrecondition(condition: .onQueue(queue))
    guard running else { return }
    if !ledger.paused { handle(segmenter.finish(at: audioNow)) }
    flush()
    let end = ledger.end(current: nextBoundary - 1)
    if let gap = end.gap { write(NightLog.gap(fromI: gap.fromI, toI: gap.toI)) }
    running = false
    timer?.cancel()
    timer = nil
    motion.stopAccelerometerUpdates()
    for observer in observers { NotificationCenter.default.removeObserver(observer) }
    observers = []
    stopEngine()
    releaseAudioSession()
    write(
      NightLog.stop(
        i: end.i, reason: reason, at: Date(), battery: battery.level, charging: battery.charging))
    try? file?.close()
    file = nil
  }

  /// While the app plays a sound of its own (an alarm): the epochs go on,
  /// but no loud stretch is cut; the open one closes at once.
  func setSoundsMuted(_ muted: Bool) {
    dispatchPrecondition(condition: .onQueue(queue))
    guard running else { return }
    handle(segmenter.setMuted(muted, at: audioNow))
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

  /// The session time at the end of the last buffer heard.
  private var audioNow: Double {
    sampleRate > 0 ? anchor + Double(frames) / sampleRate : elapsed
  }

  private func configureAudioSession() throws {
    let session = AVAudioSession.sharedInstance()
    // A restart or resume keeps what the start saved. After a media
    // services reset the session lost its configuration, but what the
    // night found before it began is still what to give back.
    previousSession.save {
      PreviousSession(
        category: session.category, mode: session.mode, options: session.categoryOptions,
        noSystemAlerts: session.prefersNoInterruptionsFromSystemAlerts)
    }
    try session.setCategory(
      .playAndRecord, mode: .measurement, options: [.mixWithOthers, .defaultToSpeaker])
    // An incoming call's ringing does not interrupt; answering it does.
    try session.setPrefersNoInterruptionsFromSystemAlerts(true)
    try session.setActive(true)
  }

  /// Gives back the session as the night found it, so nothing played
  /// after the night inherits its play-and-record measurement mode. Only
  /// once the engine is off and `running` is false: never under a night
  /// that records.
  ///
  /// It deactivates only a session the app had not set (`soloAmbient`), so
  /// other apps' audio resumes; one the app had set may still play (sleep
  /// sounds, an alarm), and deactivating would stop it.
  private func releaseAudioSession() {
    dispatchPrecondition(condition: .onQueue(queue))
    guard !running, engine == nil else {
      log.error("Session not released: the night still records")
      return
    }
    guard let previous = previousSession.take() else { return }
    let session = AVAudioSession.sharedInstance()
    if previous.category == .soloAmbient {
      do {
        try session.setActive(false, options: .notifyOthersOnDeactivation)
      } catch {
        log.error("Session not deactivated: \(error.localizedDescription)")
      }
    }
    do {
      try session.setPrefersNoInterruptionsFromSystemAlerts(previous.noSystemAlerts)
      try session.setCategory(previous.category, mode: previous.mode, options: previous.options)
    } catch {
      log.error("Session not restored: \(error.localizedDescription)")
    }
  }

  private func startEngine() throws {
    let engine = AVAudioEngine()
    let input = engine.inputNode
    let format = input.outputFormat(forBus: 0)
    guard format.sampleRate > 0, format.channelCount > 0 else {
      throw CaptureError.audioUnavailable("No microphone input")
    }
    sampleRate = format.sampleRate
    ring = AudioRing(capacity: Int(format.sampleRate * Self.preRollCapacity))
    generation += 1
    let current = generation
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
  }

  private func process(_ buffer: AVAudioPCMBuffer) {
    guard running, !ledger.paused, let data = buffer.floatChannelData else { return }
    let count = Int(buffer.frameLength)
    let samples = UnsafeBufferPointer(start: data[0], count: count)
    let meanSquare = Level.meanSquare(samples)
    let at = audioNow
    let duration = Double(count) / sampleRate
    frames += Int64(count)
    builder.addBuffer(meanSquare: meanSquare)
    if let segment {
      do {
        try segment.writer.write(samples)
      } catch {
        log.error("Segment not written: \(error.localizedDescription)")
      }
    }
    ring.append(samples)
    handle(
      segmenter.level(
        Level.decibels(meanSquare: meanSquare), floor: floor.value, at: at, duration: duration,
        buffered: Double(ring.count) / sampleRate))
  }

  // MARK: Segments

  private func handle(_ outputs: [Segmenter.Output]) {
    for output in outputs {
      switch output {
      case .open(let at): openSegment(from: at)
      case .close(let sound): closeSegment(sound)
      }
    }
  }

  /// Starts a segment file with the ring's audio from [at] to now.
  private func openSegment(from at: Double) {
    guard segmentsStarted < Segmenter.limit else { return }
    let name = NightLog.segmentName(base: base, number: segmentsStarted + 1)
    let url = folder.appendingPathComponent(name)
    do {
      let writer = try SegmentWriter(url: url, sampleRate: sampleRate)
      try FileManager.default.setAttributes(Self.protection, ofItemAtPath: url.path)
      try Self.excludeFromBackup(url)
      let count = Int(((audioNow - at) * sampleRate).rounded())
      try writer.write(ring.samples.suffix(count))
      segment = (writer, name)
      segmentsStarted += 1
    } catch {
      log.error("Segment not started: \(error.localizedDescription)")
    }
  }

  private func closeSegment(_ sound: SoundSegment) {
    guard let segment else { return }
    self.segment = nil
    segment.writer.close()
    write(NightLog.sound(sound, file: segment.file))
    soundsWritten += 1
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
  /// reset): build it again at once. The epoch goes on; an open segment
  /// ends, as the input's format may have changed.
  private func restart(retry: Int = 0) {
    guard running else { return }
    if ledger.paused {
      resume()
      return
    }
    handle(segmenter.finish(at: audioNow))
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
    handle(segmenter.finish(at: audioNow))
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
