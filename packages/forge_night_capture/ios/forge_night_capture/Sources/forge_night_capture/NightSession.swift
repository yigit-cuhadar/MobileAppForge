import AVFoundation
import CoreMotion
import Foundation
import NightCaptureCore
import UIKit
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
/// be suspended, and retried a few times. Only if that fails, if engines
/// stop again and again ([Rebuilds]) or in an interruption (a call, another
/// app's audio), capture pauses: it resumes when the interruption ends, and
/// every epoch boundary tries too, as does opening the app. The epochs go
/// on through a pause with their movement; those the process was suspended
/// in are written as a gap.
///
/// In the background only the microphone keeps the process running, and
/// iOS may refuse to start it there. So from the first restart refused
/// until the microphone is heard again, silence plays ([keepAlive]): the
/// tries go on, and an alarm of the app's still rings. In an interruption
/// it does not play, and the process may be suspended until it ends.
///
/// While the app plays a sound of its own, the audio session leaves the
/// measurement mode, which would play it far too quietly ([ModePlan]).
///
/// What happens to the audio is told in the device's log and in the night
/// log's `note` lines, which stay with the night.
final class NightSession {
  static let preRollCapacity = 3.0
  static let restartRetries = 3
  static let restartWait = 0.5
  /// Notes in the night log, so that nothing unforeseen fills it.
  static let maxNotes = 500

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
  /// Looks every second whether the engine still hears and a mode is due.
  private var watcher: DispatchSourceTimer?
  private var observers: [NSObjectProtocol] = []
  private var engineObserver: NSObjectProtocol?
  /// Each engine's number: its tap buffers and notifications that arrive
  /// after it was replaced are dropped.
  private var generation = 0

  private var builder = EpochBuilder()
  /// One for each mode, whose levels do not compare.
  private var floors: [SessionMode: NoiseFloor] = [:]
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
  private var hearing = Hearing()
  private var rebuilds = Rebuilds()
  private var plan = ModePlan()
  /// iOS refuses a start in the background, so a night starts in front.
  /// False from the moment the app is about to leave it.
  private var inFront = true
  /// From an interruption's begin to its end or an engine that starts, as
  /// not every one tells its end.
  private var interrupted = false
  /// Plays silence ([keepAlive]), and whether it did at the last try.
  private var keeper: AVAudioPlayer?
  private var kept: Bool?
  /// The last note, and how many the night log has.
  private var noted = ""
  private var notes = 0
  /// The session as the night found it, for [releaseAudioSession].
  private var previousSession = FoundSession<SavedAudioSession>()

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
      try configureAudioSession(plan.mode)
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
    let watcher = DispatchSource.makeTimerSource(queue: queue)
    watcher.schedule(deadline: .now() + 1, repeating: 1, leeway: .milliseconds(200))
    watcher.setEventHandler { [weak self] in self?.watch() }
    self.watcher = watcher
    watcher.resume()
    follow()
  }

  /// Ends the capture (a stop, or the 14-hour limit): the open segment
  /// closes, the engine and the audio session go off, and the `stop` line holds what the `end` line will
  /// carry once the morning pass has classified the night (`Finisher`).
  func endCapture(reason: NightLog.EndReason, battery: Battery) {
    dispatchPrecondition(condition: .onQueue(queue))
    guard running else { return }
    if !ledger.paused { handle(segmenter.finish(at: audioNow)) }
    flush()
    let epochs = nextBoundary - 1
    if let gap = ledger.end(current: epochs) {
      write(NightLog.gap(fromI: gap.fromI, toI: gap.toI))
    }
    running = false
    timer?.cancel()
    timer = nil
    watcher?.cancel()
    watcher = nil
    motion.stopAccelerometerUpdates()
    for observer in observers { NotificationCenter.default.removeObserver(observer) }
    observers = []
    stopEngine()
    endSilence()
    releaseAudioSession()
    write(
      NightLog.stop(
        i: epochs, reason: reason, at: Date(), battery: battery.level, charging: battery.charging))
    try? file?.close()
    file = nil
  }

  /// While the app plays a sound of its own (an alarm): the epochs go on,
  /// marked, but no loud stretch is cut; the open one closes at once. The
  /// audio session's mode follows.
  func setSoundsMuted(_ muted: Bool) {
    dispatchPrecondition(condition: .onQueue(queue))
    guard running else { return }
    if muted != plan.playing { note(muted ? "The app plays a sound" : "The app's sound ended") }
    plan.setPlaying(muted, at: elapsed)
    follow()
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
    // More than one after the process was suspended.
    let current = min(Epoch.index(elapsed: elapsed), NightLog.limitEpochs)
    repeat {
      endEpoch(nextBoundary - 1)
      nextBoundary += 1
    } while nextBoundary - 1 < current
    if ledger.paused { resume() }
    if nextBoundary - 1 >= NightLog.limitEpochs {
      onLimit()
      return
    }
    scheduleTick()
  }

  private func endEpoch(_ i: Int) {
    let (written, gap) = ledger.ended(i, builder.coverage)
    let epoch = builder.take(i: i)
    guard written else { return }
    if let gap {
      flush()
      write(NightLog.gap(fromI: gap.fromI, toI: gap.toI))
    }
    if !epoch.playing && epoch.levelMean > Level.silence {
      floors[plan.mode, default: NoiseFloor()].add(levelMean: epoch.levelMean)
    }
    pending.append(epoch.line)
    if pending.count == 2 { flush() }
  }

  // MARK: Audio

  /// The session time at the end of the last buffer heard.
  private var audioNow: Double {
    sampleRate > 0 ? anchor + Double(frames) / sampleRate : elapsed
  }

  private func configureAudioSession(_ mode: SessionMode) throws {
    let session = AVAudioSession.sharedInstance()
    // A restart or resume keeps what the start saved. After a media
    // services reset the session lost its configuration, but what the
    // night found before it began is still what to give back.
    previousSession.save {
      logAudioSession("Audio session found")
      return .current()
    }
    try setCategory(mode)
    // An incoming call's ringing does not interrupt; answering it does.
    try session.setPrefersNoInterruptionsFromSystemAlerts(true)
    try session.setActive(true)
  }

  private func setCategory(_ mode: SessionMode) throws {
    try AVAudioSession.sharedInstance().setCategory(
      .playAndRecord, mode: mode.audioMode, options: [.mixWithOthers, .defaultToSpeaker])
  }

  /// While the app plays a sound, the session may be without
  /// `defaultToSpeaker` ([change]), which is of use only when a route is
  /// chosen, as when headphones are taken out: where that sends the sound to
  /// the receiver, the option is set again.
  private func leaveReceiver() {
    let session = AVAudioSession.sharedInstance()
    guard engine != nil, !session.categoryOptions.contains(.defaultToSpeaker),
      session.currentRoute.outputs.contains(where: { $0.portType == .builtInReceiver })
    else { return }
    do {
      try setCategory(plan.mode)
      note("Audio session set to the speaker again")
    } catch {
      note("Audio session not set to the speaker: \(error.localizedDescription)")
    }
  }

  /// Gives back the session as the night found it, so nothing played
  /// after the night inherits its play-and-record session. Only
  /// once the engine is off and `running` is false: never under a night
  /// that records.
  private func releaseAudioSession() {
    dispatchPrecondition(condition: .onQueue(queue))
    guard !running, engine == nil else {
      log.error("Session not released: the night still records")
      return
    }
    logAudioSession("Audio session held")
    previousSession.take()?.restore()
    logAudioSession("Audio session given back")
  }

  /// The session as it stands, for a device check of how loud the app's
  /// own sounds play in a night: measurement mode lowers the playback
  /// level, and the receiver or another system volume would too.
  private func logAudioSession(_ when: String) {
    let session = AVAudioSession.sharedInstance()
    let route = session.currentRoute
    let ports = (route.inputs + route.outputs).map(\.portType.rawValue).joined(separator: " > ")
    note(
      """
      \(when): \(session.category.rawValue) \(session.mode.rawValue) \
      options \(session.categoryOptions.rawValue), \(ports), \
      volume \(session.outputVolume), \(session.sampleRate) Hz, \
      \(session.outputNumberOfChannels) out
      """)
  }

  private static var route: String {
    let route = AVAudioSession.sharedInstance().currentRoute
    return (route.inputs + route.outputs).map(\.uid).joined(separator: " > ")
  }

  /// Says what is not the same as just before.
  private func note(_ text: String) {
    guard text != noted else { return }
    noted = text
    log.notice("\(text, privacy: .public)")
    guard notes < Self.maxNotes else { return }
    notes += 1
    write(NightLog.note(at: elapsed, text))
  }

  /// Starts an engine in the mode wanted, or at once in the one to fall
  /// back to. Its caller then calls [follow].
  private func startListening() throws {
    let mode = plan.wanted(at: elapsed)
    do {
      try listen(in: mode)
    } catch {
      guard let fallback = plan.fallback(from: mode, inFront: inFront) else { throw error }
      note("No microphone in the \(mode.rawValue) mode: \(error.localizedDescription)")
      stopEngine()
      try listen(in: fallback)
      plan.refused(mode, at: elapsed)
    }
  }

  private func listen(in mode: SessionMode) throws {
    try configureAudioSession(mode)
    try startEngine()
    plan.started(in: mode, at: elapsed)
    interrupted = false
  }

  private func watch() {
    guard running else { return }
    guard let engine else { return follow() }
    if !engine.isRunning || plan.silenced(at: elapsed) { return engineStopped() }
    if hearing.fellSilent(at: Self.hostNow) { note("The microphone is silent") }
    follow()
  }

  /// Changes the session to the mode [plan] has due, if any, and cuts as it
  /// says; without an engine, keeps the process and its sounds going.
  private func follow() {
    guard running else { return }
    builder.playing = plan.playing
    guard engine != nil else {
      keepAlive()
      playWithoutEngine()
      return
    }
    // The proofs are the route's, whose change may not be told yet.
    if plan.due(at: elapsed, inFront: inFront) != nil { lookAtRoute() }
    if let mode = plan.due(at: elapsed, inFront: inFront) { change(to: mode) }
    if plan.waits(at: elapsed, inFront: inFront) {
      note("The audio session's mode stays until the app is in front")
    }
    handle(segmenter.setMuted(!plan.cuts(at: elapsed), at: audioNow))
  }

  /// With no engine to stop, a sound of the app's has its mode at once. The
  /// next engine starts in the mode wanted then.
  private func playWithoutEngine() {
    let session = AVAudioSession.sharedInstance()
    guard plan.playing, !interrupted, session.mode != SessionMode.playback.audioMode else { return }
    do {
      try setCategory(.playback)
      note("Audio session set to playback without the microphone")
    } catch {
      note("Audio session not changed to playback: \(error.localizedDescription)")
    }
  }

  /// Changes the mode under the running engine, which is not stopped for
  /// it: it runs on, or stops by itself and is built again.
  ///
  /// For a sound the mode alone, which drops `defaultToSpeaker`: the whole
  /// category takes three times as long, all of it silent. The way back sets
  /// the whole category, so the option is there whenever nothing plays: an
  /// alarm activates the session before it is given its mode, and headphones
  /// may be taken out in between.
  private func change(to mode: SessionMode) {
    let began = Self.hostNow
    do {
      switch mode {
      case .playback: try AVAudioSession.sharedInstance().setMode(mode.audioMode)
      case .measurement: try setCategory(mode)
      }
    } catch {
      note("Audio session not changed to \(mode.rawValue): \(error.localizedDescription)")
      plan.refused(mode, at: elapsed)
      return
    }
    plan.change(to: mode, at: elapsed)
    let took = NightLog.number(Self.hostNow - began, 2)
    note("Audio session set to \(mode.rawValue) in \(took) s")
    leaveReceiver()
  }

  /// The microphone was heard for long enough after an engine's start or a
  /// change of mode.
  private func settled(_ trial: ModePlan.Trial) {
    logAudioSession(
      trial == .change ? "The microphone ran on through the change" : "The microphone is heard")
    endSilence()
    follow()
  }

  /// The engine runs on without the microphone since a change of mode. It is
  /// built again only in front, as iOS may refuse a new one behind the lock.
  private func broughtZeros() {
    note("The microphone brings only zeros since the change")
    inFront ? restart() : follow()
  }

  private static var hostNow: Double { hostSeconds(mach_absolute_time()) }

  private static func hostSeconds(_ time: UInt64) -> Double {
    AVAudioTime.seconds(forHostTime: time)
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
    input.installTap(onBus: 0, bufferSize: 4800, format: format) { [weak self] buffer, time in
      guard let self else { return }
      let host = Self.hostSeconds(time.isHostTimeValid ? time.hostTime : mach_absolute_time())
      self.queue.async {
        guard current == self.generation else { return }
        self.process(buffer, from: host)
      }
    }
    engine.prepare()
    try engine.start()
    self.engine = engine
    anchor = elapsed
    frames = 0
    hearing.started(at: Self.hostNow)
    engineObserver = NotificationCenter.default.addObserver(
      forName: .AVAudioEngineConfigurationChange, object: engine, queue: nil
    ) { [weak self] _ in
      guard let self else { return }
      self.queue.async {
        guard current == self.generation else { return }
        self.engineStopped()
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

  /// [host] is the buffer's start on the host's clock.
  private func process(_ buffer: AVAudioPCMBuffer, from host: Double) {
    guard running, !ledger.paused, let data = buffer.floatChannelData else { return }
    let count = Int(buffer.frameLength)
    let samples = UnsafeBufferPointer(start: data[0], count: count)
    let meanSquare = Level.meanSquare(samples)
    let duration = Double(count) / sampleRate
    let missed = hearing.heard(from: host, to: host + duration)
    if missed > 0 {
      note("The microphone missed \(NightLog.number(missed, 2)) s")
      // The night's clock goes on over it; a new engine's starts by itself.
      if frames > 0 { frames += Int64(missed * sampleRate) }
    }
    let at = audioNow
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
    let level = Level.decibels(meanSquare: meanSquare)
    handle(
      segmenter.level(
        level, floor: floors[plan.mode, default: NoiseFloor()].value, at: at, duration: duration,
        buffered: Double(ring.count) / sampleRate))
    let age = Self.hostNow - host - duration
    switch plan.heard(to: elapsed - age, silent: level <= Level.silence) {
    case .heard(let trial): settled(trial)
    case .zeros: broughtZeros()
    case nil: break
    }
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
          case .began:
            self.note("Interrupted")
            self.interrupted = true
            self.endSilence()
            self.pause()
          // With or without `shouldResume`: the night goes on.
          case .ended:
            self.interrupted = false
            self.resume()
          @unknown default: break
          }
        }
      },
      center.addObserver(
        forName: AVAudioSession.mediaServicesWereResetNotification, object: nil, queue: nil
      ) { [weak self] _ in
        guard let self else { return }
        self.queue.async {
          // Its players are dead with it.
          self.endSilence()
          self.engineStopped()
        }
      },
      center.addObserver(
        forName: AVAudioSession.routeChangeNotification, object: nil, queue: nil
      ) { [weak self] _ in
        guard let self else { return }
        self.queue.async { if self.running { self.lookAtRoute() } }
      },
      center.addObserver(
        forName: UIApplication.willResignActiveNotification, object: nil, queue: nil
      ) { [weak self] _ in
        guard let self else { return }
        self.queue.async { self.leaveFront() }
      },
      center.addObserver(
        forName: UIApplication.didBecomeActiveNotification, object: nil, queue: nil
      ) { [weak self] _ in
        guard let self else { return }
        self.queue.async { self.comeToFront() }
      },
    ]
  }

  private func lookAtRoute() {
    leaveReceiver()
    guard plan.routed(to: Self.route) else { return }
    logAudioSession("Audio route")
    if inFront { plan.probe() }
  }

  private func leaveFront() {
    guard running else { return }
    note("The app leaves the front")
    plan.leave()
    follow()
    inFront = false
  }

  private func comeToFront() {
    guard running else { return }
    note("The app is in front")
    inFront = true
    if ledger.paused { return resume() }
    plan.probe()
    follow()
  }

  /// The engine stopped by itself (its configuration changed, or the media
  /// services reset), or no longer hears.
  private func engineStopped() {
    guard running else { return }
    note("The audio engine stopped")
    plan.stopped()
    if ledger.paused || rebuilds.atOnce(at: elapsed) { return restart() }
    pause()
    follow()
  }

  /// Builds the engine again at once. The epoch goes on; an open segment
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
      try startListening()
      follow()
    } catch {
      note("Not restarted (retry \(retry)): \(error.localizedDescription)")
      follow()
      guard retry < Self.restartRetries else { return pause() }
      queue.asyncAfter(deadline: .now() + Self.restartWait) { [weak self] in
        // Another stop may have built one meanwhile.
        guard let self, self.engine == nil else { return }
        self.restart(retry: retry + 1)
      }
    }
  }

  private func pause() {
    guard running, !ledger.paused else { return }
    ledger.pause()
    handle(segmenter.finish(at: audioNow))
    flush()
    stopEngine()
    plan.paused()
  }

  private func resume() {
    guard running, ledger.paused else { return }
    do {
      try startListening()
    } catch {
      note("Not resumed: \(error.localizedDescription)")
      stopEngine()
      follow()
      return
    }
    if inFront { plan.probe() }
    ledger.resume()
    follow()
  }

  /// Plays silence in the session, which stays active, while the microphone
  /// does not start in the background: without either the process is
  /// suspended, and neither the next try nor an alarm comes. Never while the
  /// microphone records, in front, or in an interruption.
  private func keepAlive() {
    guard !inFront, !interrupted, keeper?.isPlaying != true else { return }
    if keeper == nil {
      keeper = try? AVAudioPlayer(data: Silence.wav)
      keeper?.numberOfLoops = -1
    }
    let plays = keeper?.play() == true
    if plays != kept {
      note(plays ? "Silence plays until the microphone is back" : "Silence does not play")
    }
    kept = plays
  }

  private func endSilence() {
    if kept == true { note("Silence ends") }
    keeper?.stop()
    keeper = nil
    kept = nil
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

extension SessionMode {
  fileprivate var audioMode: AVAudioSession.Mode {
    self == .playback ? .default : .measurement
  }
}
