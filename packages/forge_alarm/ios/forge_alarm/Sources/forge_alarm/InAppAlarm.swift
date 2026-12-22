import AVFoundation
import AlarmCore
import Foundation
import UIKit
import UserNotifications
import os

/// A failure with the code of Dart's `AlarmError`.
struct AlarmFailure: Error {
  let code: String
  let message: String
}

/// The one alarm, rung by the app's own process: at its time a wall-clock
/// timer loops the tone with a rising volume and posts the time-sensitive
/// notification with Snooze and Stop. Its record lives in `UserDefaults`;
/// a process that starts finds what the last one left (`catchUp`).
///
/// The timer is native, not Dart's: it runs on the wall clock and needs
/// only the process, which the app keeps alive in the background (a
/// recording audio session), not the Flutter engine.
@MainActor
final class InAppAlarm {
  static let shared = InAppAlarm()

  private static let key = "forge_alarm.record"
  nonisolated private static let notificationID = "forge_alarm.ringing"
  /// The categories of the ringing notification, with and without Snooze.
  private static let snoozeCategory = "forge_alarm.snooze"
  private static let stopCategory = "forge_alarm.stop"
  nonisolated static let snoozeAction = "forge_alarm.snooze"
  nonisolated static let stopAction = "forge_alarm.stop"
  /// How often the volume steps while it rises.
  private static let rampStep: DispatchTimeInterval = .milliseconds(250)
  /// How long after a tone that did not start it is tried once more.
  private static let retryDelay: DispatchTimeInterval = .seconds(1)

  /// The file path of a Flutter asset of the app; set by the plugin.
  var assetPath: (String) -> String? = { _ in nil }

  private let log = Logger(subsystem: "forge_alarm", category: "alarm")
  private let notifications = UNUserNotificationCenter.current()
  private var timer: DispatchSourceTimer?
  private var rampTimer: DispatchSourceTimer?
  private var player: AVAudioPlayer?
  /// How far the ringing tone's volume has risen, in seconds of its ramp.
  private var risen: TimeInterval = 0
  /// The session ringing replaced with `playback`, to give back after.
  private var loan = SessionLoan<ReplacedSession>()
  /// Whether ringing sent a `playAndRecord` session's output to the speaker.
  private var overridesOutput = false
  /// Checks the tone every `RingSound.checkEvery` while the alarm rings:
  /// what stops it does not always say so (a call that sends no end, a
  /// night that ends, headphones unplugged).
  private var checkTimer: DispatchSourceTimer?
  private var ringSound = RingSound()
  /// Fires when the snooze deadline ends snoozing while the alarm rings.
  private var snoozeCloseTimer: DispatchSourceTimer?
  private var started = false
  private var observers: [NSObjectProtocol] = []
  /// The status streams of the app's engines, by their plugin: each is
  /// called with the status map whenever the record changes.
  private var listeners: [ObjectIdentifier: ([String: Any]) -> Void] = [:]

  private(set) var record: AlarmRecord? {
    didSet {
      guard record != oldValue else { return }
      if let record, let data = try? JSONEncoder().encode(record) {
        UserDefaults.standard.set(data, forKey: Self.key)
      } else {
        UserDefaults.standard.removeObject(forKey: Self.key)
      }
      publish()
    }
  }

  private init() {
    if let data = UserDefaults.standard.data(forKey: Self.key) {
      record = try? JSONDecoder().decode(AlarmRecord.self, from: data)
    }
  }

  var status: [String: Any] { record?.channelMap(at: Date()) ?? AlarmRecord.noneChannelMap }

  private func publish() {
    for listener in listeners.values { listener(status) }
  }

  /// Catches up on what happened while no process ran and arms the timer,
  /// once per process however many engines register the plugin.
  func start() {
    guard !started else { return }
    started = true
    if var next = record, next.catchUp(at: Date()) {
      record = next
      silence()
    }
    // Categories are registered at every launch, not only when scheduling.
    if let record { registerCategories(record.look) }
    observeAudio()
    arm()
  }

  /// Sends the status to [listener] now and on every change, until
  /// [unlisten] with the same [owner].
  func listen(_ owner: AnyObject, _ listener: @escaping ([String: Any]) -> Void) {
    listeners[ObjectIdentifier(owner)] = listener
    listener(status)
  }

  func unlisten(_ owner: AnyObject) {
    listeners[ObjectIdentifier(owner)] = nil
  }

  // MARK: Notifications permission

  func notificationAccess() async -> String {
    Self.name(await notifications.notificationSettings().authorizationStatus)
  }

  func requestNotificationAccess() async throws -> String {
    do {
      _ = try await notifications.requestAuthorization(options: [.alert, .sound])
    } catch {
      throw AlarmFailure(code: "failed", message: String(describing: error))
    }
    return await notificationAccess()
  }

  // MARK: The alarm

  /// Sets the alarm, replacing any alarm set before, ringing or not.
  func schedule(
    at: Date, window: TimeInterval?, snooze: TimeInterval, snoozeLimit: Int?, snoozeUntil: Date?,
    look: AlarmLook, tone: AlarmTone
  ) throws {
    guard assetPath(tone.asset) != nil else {
      throw AlarmFailure(code: "failed", message: "No tone at \(tone.asset)")
    }
    silence()
    record = AlarmRecord(
      at: at, window: window, snooze: snooze, snoozeLimit: snoozeLimit, snoozeUntil: snoozeUntil,
      look: look, tone: tone)
    registerCategories(look)
    arm()
  }

  /// Rings the set alarm now; one ringing or snoozed is left as it is.
  func ringNow() throws {
    guard let current = record, current.phase != .stopped else {
      throw AlarmFailure(code: "noAlarm", message: "No alarm is set")
    }
    guard current.phase == .scheduled else { return }
    ring()
  }

  /// Snoozes the ringing alarm; one not ringing, past its snooze limit or
  /// whose snooze would end after its deadline is left as it is.
  func snooze() {
    guard var next = record, next.snooze(at: Date()) else { return }
    silence()
    record = next
    arm()
  }

  /// The notification's Snooze: refused, the alarm rings on and its
  /// notification, gone with the tap, comes back offering Stop only.
  func snoozeFromNotification() {
    snooze()
    guard let record, record.phase == .alerting else { return }
    repost(record)
  }

  /// The notification's Stop.
  func stop() {
    guard var next = record, next.stop() else { return }
    silence()
    record = next
    arm()
  }

  /// Cancels the alarm, ringing or not, and forgets it.
  func cancel() {
    silence()
    record = nil
    arm()
  }

  /// Whether a notification is this alarm's.
  nonisolated static func owns(_ request: UNNotificationRequest) -> Bool {
    request.identifier == notificationID
  }

  // MARK: Ringing

  /// Sets the timer for the alarm's next ring, if it has one.
  private func arm() {
    timer?.cancel()
    timer = nil
    guard let next = record?.nextRingAt else { return }
    let timer = DispatchSource.makeTimerSource(queue: .main)
    timer.schedule(
      wallDeadline: .now() + max(0, next.timeIntervalSinceNow), leeway: .milliseconds(100))
    timer.setEventHandler { [weak self] in
      MainActor.assumeIsolated { self?.fire() }
    }
    self.timer = timer
    timer.resume()
  }

  private func fire() {
    timer?.cancel()
    timer = nil
    guard var next = record else { return }
    let now = Date()
    let due = next.nextRingAt
    switch next.fire(at: now) {
    case .none: return
    case .wait: arm()
    case .missed:
      let late = due.map { now.timeIntervalSince($0) } ?? 0
      log.error("Missed: the timer fired \(late, privacy: .public) s late")
      record = next
    case .ring: ring()
    }
  }

  /// Rings with the tone; while it does not play, the notification sounds
  /// instead and the tone is tried again at every check ([RingSound]).
  private func ring() {
    guard var next = record, next.ring(at: Date()) else { return }
    timer?.cancel()
    timer = nil
    record = next
    post(next)
    watch()
    closeSnoozeOnTime(next)
    guard !play(next.tone) else { return }
    DispatchQueue.main.asyncAfter(deadline: .now() + Self.retryDelay) { [weak self] in
      MainActor.assumeIsolated { self?.checkSound() }
    }
  }

  /// At the snooze deadline's last moment the notification offers Stop
  /// only and the app hears that it can no longer snooze.
  private func closeSnoozeOnTime(_ record: AlarmRecord) {
    snoozeCloseTimer?.cancel()
    snoozeCloseTimer = nil
    guard let closes = record.snoozeClosesAt, record.canSnooze(at: Date()) else { return }
    let timer = DispatchSource.makeTimerSource(queue: .main)
    timer.schedule(
      wallDeadline: .now() + max(0, closes.timeIntervalSinceNow), leeway: .milliseconds(100))
    timer.setEventHandler { [weak self] in
      MainActor.assumeIsolated {
        guard let self else { return }
        self.snoozeCloseTimer?.cancel()
        self.snoozeCloseTimer = nil
        guard let record = self.record, record.phase == .alerting else { return }
        self.repost(record)
        self.publish()
      }
    }
    snoozeCloseTimer = timer
    timer.resume()
  }

  /// Posts the ringing notification again as it stands, sounding only
  /// while the tone does not play.
  private func repost(_ record: AlarmRecord) {
    post(record, sound: ringSound.fallback ? notificationSound(record.tone) : nil)
  }

  private func watch() {
    checkTimer?.cancel()
    let timer = DispatchSource.makeTimerSource(queue: .main)
    let every = DispatchTimeInterval.milliseconds(Int(RingSound.checkEvery * 1000))
    timer.schedule(deadline: .now() + every, repeating: every)
    timer.setEventHandler { [weak self] in
      MainActor.assumeIsolated { self?.checkSound() }
    }
    checkTimer = timer
    timer.resume()
  }

  /// While the alarm rings: a tone that does not play, or stands still, is
  /// started again, or the notification sounds instead.
  private func checkSound() {
    guard let record, record.phase == .alerting else { return }
    var playing = false
    if let player, player.isPlaying {
      playing = ringSound.moves(position: player.currentTime, at: Date())
      if !playing { log.error("The tone stands still") }
    }
    post(ringSound.check(playing: playing, at: Date()) { play(record.tone) }, record)
  }

  /// Starts the tone, at the volume this ring has reached, whether it played
  /// before or not; whether it started.
  private func play(_ tone: AlarmTone) -> Bool {
    rampTimer?.cancel()
    rampTimer = nil
    player?.stop()
    player = nil
    guard let path = assetPath(tone.asset) else {
      log.error("No tone at \(tone.asset, privacy: .public)")
      return false
    }
    do {
      try activateSession()
      let player = try AVAudioPlayer(contentsOf: URL(fileURLWithPath: path))
      player.numberOfLoops = -1
      player.volume = tone.volume(after: risen)
      player.prepareToPlay()
      guard player.play() else {
        log.error("The tone did not start")
        return false
      }
      self.player = player
      rise(tone)
      return true
    } catch {
      log.error("The tone did not start: \(error.localizedDescription, privacy: .public)")
      return false
    }
  }

  private func rise(_ tone: AlarmTone) {
    rampTimer?.cancel()
    let since = Date() - risen
    let timer = DispatchSource.makeTimerSource(queue: .main)
    timer.schedule(deadline: .now() + Self.rampStep, repeating: Self.rampStep)
    timer.setEventHandler { [weak self] in
      MainActor.assumeIsolated {
        guard let self, let player = self.player, player.isPlaying else { return }
        self.risen = Date().timeIntervalSince(since)
        player.volume = tone.volume(after: self.risen)
        if self.risen >= tone.ramp {
          self.rampTimer?.cancel()
          self.rampTimer = nil
        }
      }
    }
    rampTimer = timer
    timer.resume()
  }

  /// Plays through the app's audio session as it stands when it already
  /// plays (a recording in `playAndRecord`, say), so nothing it runs is
  /// stopped; otherwise sets `playback`, which sounds through the silent
  /// switch, for the ring's length, and gives back the session it found
  /// (`SessionLoan`). A session taken from under the ringing and given up
  /// is taken back.
  ///
  /// A `playAndRecord` session without `defaultToSpeaker` plays through
  /// the earpiece: then the ring sends it to the speaker and gives it back
  /// after. Only then, since changing the route restarts an audio engine
  /// that records through the session.
  private func activateSession() throws {
    let session = AVAudioSession.sharedInstance()
    if loan.ring(in: Self.use(session), found: { ReplacedSession(session) }) {
      try session.setCategory(.playback, mode: .default, options: [])
    }
    try session.setActive(true)
    if session.category == .playAndRecord, !overridesOutput,
      session.currentRoute.outputs.contains(where: { $0.portType == .builtInReceiver })
    {
      try session.overrideOutputAudioPort(.speaker)
      overridesOutput = true
    }
  }

  /// Ends the sound and the notification.
  private func silence() {
    rampTimer?.cancel()
    rampTimer = nil
    checkTimer?.cancel()
    checkTimer = nil
    snoozeCloseTimer?.cancel()
    snoozeCloseTimer = nil
    ringSound = RingSound()
    player?.stop()
    player = nil
    risen = 0
    let session = AVAudioSession.sharedInstance()
    if overridesOutput {
      overridesOutput = false
      try? session.overrideOutputAudioPort(.none)
    }
    // Only a session still in the category ringing set is the alarm's to
    // give back now: another part of the app (a night's recording) may
    // have set its own since, and gives back the alarm's later.
    if let replaced = loan.end(in: Self.use(session)) { giveBack(replaced) }
    removeNotification()
  }

  /// The session is the alarm's `playback` again after another part of the
  /// app gave it back: the session the ringing replaced is given back.
  private func sessionChanged() {
    let session = AVAudioSession.sharedInstance()
    let ringing = record?.phase == .alerting
    if let replaced = loan.changed(to: Self.use(session), ringing: ringing) { giveBack(replaced) }
  }

  private func giveBack(_ replaced: ReplacedSession) {
    let session = AVAudioSession.sharedInstance()
    try? session.setActive(false, options: .notifyOthersOnDeactivation)
    do {
      try session.setCategory(replaced.category, mode: replaced.mode, options: replaced.options)
    } catch {
      log.error("Session not restored: \(error.localizedDescription, privacy: .public)")
    }
  }

  /// A call or another app's audio stops the tone: the alarm rings on
  /// without it until it plays again, at the interruption's end, when the
  /// app becomes active (after any Stop or Snooze that opened it), on a
  /// route change or on the check. So too after the media services reset.
  private func observeAudio() {
    guard observers.isEmpty else { return }
    let center = NotificationCenter.default
    observers = [
      center.addObserver(
        forName: AVAudioSession.interruptionNotification, object: nil, queue: .main
      ) { [weak self] notification in
        guard
          let raw = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
          let type = AVAudioSession.InterruptionType(rawValue: raw)
        else { return }
        MainActor.assumeIsolated {
          guard let self, let record = self.record, record.phase == .alerting else { return }
          switch type {
          case .began: self.post(self.ringSound.toneStopped(), record)
          case .ended: self.checkSound()
          @unknown default: break
          }
        }
      },
      // Headphones unplugged pause the tone; a category set elsewhere may
      // give back the alarm's session.
      center.addObserver(
        forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main
      ) { [weak self] _ in
        MainActor.assumeIsolated {
          self?.sessionChanged()
          self?.checkSound()
        }
      },
      // Becoming active may be for the notification's Stop or Snooze,
      // which arrives just after: the tone waits for it.
      center.addObserver(
        forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main
      ) { [weak self] _ in
        MainActor.assumeIsolated {
          guard let self else { return }
          self.sessionChanged()
          guard self.record?.phase == .alerting else { return }
          self.ringSound.becameActive(at: Date())
          let hold = DispatchTimeInterval.milliseconds(Int(RingSound.hold * 1000))
          DispatchQueue.main.asyncAfter(deadline: .now() + hold) { [weak self] in
            MainActor.assumeIsolated { self?.checkSound() }
          }
        }
      },
      center.addObserver(
        forName: AVAudioSession.mediaServicesWereResetNotification, object: nil, queue: .main
      ) { [weak self] _ in
        MainActor.assumeIsolated {
          guard let self else { return }
          self.player = nil
          // The reset session is the system's default, not one to give back.
          self.loan.reset()
          self.overridesOutput = false
          self.checkSound()
        }
      },
    ]
  }

  // MARK: The notification

  /// Adds the ringing notification's categories to the app's others.
  private func registerCategories(_ look: AlarmLook) {
    let snooze = UNNotificationAction(identifier: Self.snoozeAction, title: look.snooze)
    let stop = UNNotificationAction(
      identifier: Self.stopAction, title: look.stop, options: [.foreground])
    let mine: Set<UNNotificationCategory> = [
      UNNotificationCategory(
        identifier: Self.snoozeCategory, actions: [snooze, stop], intentIdentifiers: []),
      UNNotificationCategory(
        identifier: Self.stopCategory, actions: [stop], intentIdentifiers: []),
    ]
    Task {
      let others = await notifications.notificationCategories().filter {
        $0.identifier != Self.snoozeCategory && $0.identifier != Self.stopCategory
      }
      notifications.setNotificationCategories(others.union(mine))
    }
  }

  /// Posts the ringing notification again as [change] says, if it changes.
  /// A silent one first removes the sounding one, so its sound ends too.
  private func post(_ change: RingSound.Notification?, _ record: AlarmRecord) {
    switch change {
    case nil: return
    case .sounding: post(record, sound: notificationSound(record.tone))
    case .silent:
      notifications.removeDeliveredNotifications(withIdentifiers: [Self.notificationID])
      post(record)
    }
  }

  /// Posts the ringing notification, or replaces it. It has a [sound] only
  /// while the tone does not play.
  private func post(_ record: AlarmRecord, sound: UNNotificationSound? = nil) {
    let content = UNMutableNotificationContent()
    content.title = record.look.title
    content.categoryIdentifier =
      record.canSnooze(at: Date()) ? Self.snoozeCategory : Self.stopCategory
    content.interruptionLevel = .timeSensitive
    content.sound = sound
    notifications.add(
      UNNotificationRequest(identifier: Self.notificationID, content: content, trigger: nil)
    ) { [log] error in
      if let error {
        log.error("Not posted: \(error.localizedDescription, privacy: .public)")
      }
    }
  }

  /// The tone as a notification sound when it fits the system's limits
  /// (PCM, IMA4, µ-law or a-law in WAV, CAF or AIFF, under 30 seconds),
  /// copied to `Library/Sounds`, where notifications find sounds; otherwise
  /// the default sound.
  private func notificationSound(_ tone: AlarmTone) -> UNNotificationSound {
    guard let path = assetPath(tone.asset) else { return .default }
    let url = URL(fileURLWithPath: path)
    let fileType = url.pathExtension.lowercased()
    guard ["wav", "caf", "aif", "aiff"].contains(fileType),
      let file = try? AVAudioFile(forReading: url),
      [kAudioFormatLinearPCM, kAudioFormatAppleIMA4, kAudioFormatULaw, kAudioFormatALaw]
        .contains(file.fileFormat.streamDescription.pointee.mFormatID),
      Double(file.length) / file.fileFormat.sampleRate < 30
    else { return .default }
    let name = "forge_alarm." + tone.asset.replacingOccurrences(of: "/", with: "_")
    let files = FileManager.default
    do {
      let sounds = try files.url(
        for: .libraryDirectory, in: .userDomainMask, appropriateFor: nil, create: true
      ).appendingPathComponent("Sounds")
      try files.createDirectory(at: sounds, withIntermediateDirectories: true)
      let copy = sounds.appendingPathComponent(name)
      if files.fileExists(atPath: copy.path) { try files.removeItem(at: copy) }
      try files.copyItem(at: url, to: copy)
    } catch {
      log.error("Tone not copied: \(error.localizedDescription, privacy: .public)")
      return .default
    }
    return UNNotificationSound(named: UNNotificationSoundName(name))
  }

  private func removeNotification() {
    notifications.removePendingNotificationRequests(withIdentifiers: [Self.notificationID])
    notifications.removeDeliveredNotifications(withIdentifiers: [Self.notificationID])
  }

  private struct ReplacedSession {
    let category: AVAudioSession.Category
    let mode: AVAudioSession.Mode
    let options: AVAudioSession.CategoryOptions

    init(_ session: AVAudioSession) {
      category = session.category
      mode = session.mode
      options = session.categoryOptions
    }
  }

  private static func use(_ session: AVAudioSession) -> SessionUse {
    switch session.category {
    case .playback: .playback
    case .playAndRecord: .playAndRecord
    default: .other
    }
  }

  private static func name(_ status: UNAuthorizationStatus) -> String {
    switch status {
    case .notDetermined: "notDetermined"
    case .denied: "denied"
    case .authorized, .provisional, .ephemeral: "authorized"
    @unknown default: "notDetermined"
    }
  }
}
