import AVFoundation
import AlarmCore
import Foundation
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

  /// Called with the status map whenever the record changes.
  var onChange: (([String: Any]) -> Void)?
  /// The file path of a Flutter asset of the app; set by the plugin.
  var assetPath: (String) -> String? = { _ in nil }

  private let log = Logger(subsystem: "forge_alarm", category: "alarm")
  private let notifications = UNUserNotificationCenter.current()
  private var timer: DispatchSourceTimer?
  private var rampTimer: DispatchSourceTimer?
  private var player: AVAudioPlayer?
  private var ringingSince: Date?
  /// Whether ringing set the audio session's category, to undo after.
  private var ownsSession = false
  private var observers: [NSObjectProtocol] = []

  private(set) var record: AlarmRecord? {
    didSet {
      guard record != oldValue else { return }
      if let record, let data = try? JSONEncoder().encode(record) {
        UserDefaults.standard.set(data, forKey: Self.key)
      } else {
        UserDefaults.standard.removeObject(forKey: Self.key)
      }
      onChange?(status)
    }
  }

  private init() {
    if let data = UserDefaults.standard.data(forKey: Self.key) {
      record = try? JSONDecoder().decode(AlarmRecord.self, from: data)
    }
  }

  var status: [String: Any] { record?.channelMap ?? AlarmRecord.noneChannelMap }

  /// Once per process: catches up on what happened while no process ran
  /// and arms the timer.
  func start() {
    if var next = record, next.catchUp(at: Date()) {
      record = next
      removeNotification()
    }
    observeAudio()
    arm()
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
    at: Date, window: TimeInterval?, snooze: TimeInterval, snoozeLimit: Int?, look: AlarmLook,
    tone: AlarmTone
  ) throws {
    guard assetPath(tone.asset) != nil else {
      throw AlarmFailure(code: "failed", message: "No tone at \(tone.asset)")
    }
    silence()
    record = AlarmRecord(
      at: at, window: window, snooze: snooze, snoozeLimit: snoozeLimit, look: look, tone: tone)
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

  /// Snoozes the ringing alarm; one not ringing or past its snooze limit
  /// is left as it is.
  func snooze() {
    guard var next = record, next.snooze(at: Date()) else { return }
    silence()
    record = next
    arm()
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
    guard let next = record?.nextRingAt else { return }
    // A wall clock set back since arming: wait on.
    guard next <= Date() else { return arm() }
    ring()
  }

  private func ring() {
    guard var next = record, next.ring(at: Date()) else { return }
    timer?.cancel()
    timer = nil
    record = next
    play(next.tone)
    post(next)
  }

  private func play(_ tone: AlarmTone) {
    guard let path = assetPath(tone.asset) else {
      log.error("No tone at \(tone.asset, privacy: .public)")
      return
    }
    do {
      try activateSession()
      let player = try AVAudioPlayer(contentsOf: URL(fileURLWithPath: path))
      player.numberOfLoops = -1
      player.volume = tone.volume(after: 0)
      player.prepareToPlay()
      guard player.play() else {
        log.error("The tone did not start")
        return
      }
      self.player = player
      ringingSince = Date()
      rise(tone)
    } catch {
      log.error("The tone did not start: \(error.localizedDescription, privacy: .public)")
    }
  }

  private func rise(_ tone: AlarmTone) {
    rampTimer?.cancel()
    let timer = DispatchSource.makeTimerSource(queue: .main)
    timer.schedule(deadline: .now() + Self.rampStep, repeating: Self.rampStep)
    timer.setEventHandler { [weak self] in
      MainActor.assumeIsolated {
        guard let self, let player = self.player, let since = self.ringingSince else { return }
        let elapsed = Date().timeIntervalSince(since)
        player.volume = tone.volume(after: elapsed)
        if elapsed >= tone.ramp {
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
  /// switch, for the ring's length.
  private func activateSession() throws {
    let session = AVAudioSession.sharedInstance()
    if session.category != .playAndRecord && session.category != .playback {
      try session.setCategory(.playback, mode: .default, options: [])
      ownsSession = true
    }
    try session.setActive(true)
  }

  /// Ends the sound and the notification.
  private func silence() {
    rampTimer?.cancel()
    rampTimer = nil
    player?.stop()
    player = nil
    ringingSince = nil
    if ownsSession {
      ownsSession = false
      try? AVAudioSession.sharedInstance().setActive(
        false, options: .notifyOthersOnDeactivation)
    }
    removeNotification()
  }

  /// A call or another app's audio stops the tone; it plays on after, and
  /// after the media services reset.
  private func observeAudio() {
    guard observers.isEmpty else { return }
    let center = NotificationCenter.default
    observers = [
      center.addObserver(
        forName: AVAudioSession.interruptionNotification, object: nil, queue: .main
      ) { [weak self] notification in
        guard
          let raw = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
          AVAudioSession.InterruptionType(rawValue: raw) == .ended
        else { return }
        MainActor.assumeIsolated { self?.resumeSound() }
      },
      center.addObserver(
        forName: AVAudioSession.mediaServicesWereResetNotification, object: nil, queue: .main
      ) { [weak self] _ in
        MainActor.assumeIsolated {
          guard let self else { return }
          self.player = nil
          self.ownsSession = false
          self.resumeSound()
        }
      },
    ]
  }

  private func resumeSound() {
    guard let record, record.phase == .alerting else { return }
    if let player {
      try? AVAudioSession.sharedInstance().setActive(true)
      player.play()
    } else {
      play(record.tone)
    }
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

  private func post(_ record: AlarmRecord) {
    let content = UNMutableNotificationContent()
    content.title = record.look.title
    content.categoryIdentifier = record.canSnooze ? Self.snoozeCategory : Self.stopCategory
    content.interruptionLevel = .timeSensitive
    // No sound: the app plays the tone.
    notifications.add(
      UNNotificationRequest(identifier: Self.notificationID, content: content, trigger: nil)
    ) { [log] error in
      if let error {
        log.error("Not posted: \(error.localizedDescription, privacy: .public)")
      }
    }
  }

  private func removeNotification() {
    notifications.removePendingNotificationRequests(withIdentifiers: [Self.notificationID])
    notifications.removeDeliveredNotifications(withIdentifiers: [Self.notificationID])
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
