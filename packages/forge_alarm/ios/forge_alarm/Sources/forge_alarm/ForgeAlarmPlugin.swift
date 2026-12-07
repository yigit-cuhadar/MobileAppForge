import AlarmCore
import Flutter
import UIKit
import UserNotifications

/// Channels: `forge_alarm` ("notifications", "requestNotifications",
/// "openSettings", "schedule" ({at, window, snooze, snoozeLimit, snoozeUntil, title,
/// snoozeLabel, stopLabel, tone, ramp}), "ringNow", "snooze", "cancel",
/// "status") and the event channel `forge_alarm/status`, which sends the status at once
/// and on every change. Failures carry the codes of Dart's `AlarmError`.
///
/// The ringing notification's actions arrive through the app delegate,
/// which Flutter forwards to plugins once the app makes it the
/// notification center's delegate.
public class ForgeAlarmPlugin: NSObject, FlutterPlugin, FlutterStreamHandler {
  public static func register(with registrar: FlutterPluginRegistrar) {
    let plugin = ForgeAlarmPlugin()
    registrar.addMethodCallDelegate(
      plugin,
      channel: FlutterMethodChannel(name: "forge_alarm", binaryMessenger: registrar.messenger()))
    FlutterEventChannel(name: "forge_alarm/status", binaryMessenger: registrar.messenger())
      .setStreamHandler(plugin)
    registrar.addApplicationDelegate(plugin)
    MainActor.assumeIsolated {
      let alarm = InAppAlarm.shared
      alarm.assetPath = { asset in
        Bundle.main.path(forResource: FlutterDartProject.lookupKey(forAsset: asset), ofType: nil)
      }
      alarm.start()
    }
  }

  public func detachFromEngine(for registrar: FlutterPluginRegistrar) {
    MainActor.assumeIsolated { InAppAlarm.shared.unlisten(self) }
  }

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    MainActor.assumeIsolated {
      let alarm = InAppAlarm.shared
      switch call.method {
      case "notifications":
        Task { result(await alarm.notificationAccess()) }
      case "requestNotifications":
        Task {
          do {
            result(try await alarm.requestNotificationAccess())
          } catch {
            result(Self.flutterError(error))
          }
        }
      case "openSettings":
        if let url = URL(string: UIApplication.openSettingsURLString) {
          UIApplication.shared.open(url)
        }
        result(nil)
      case "schedule":
        guard let args = call.arguments as? [String: Any], let at = args["at"] as? Int,
          let snooze = args["snooze"] as? Int, let title = args["title"] as? String,
          let snoozeLabel = args["snoozeLabel"] as? String,
          let stopLabel = args["stopLabel"] as? String, let tone = args["tone"] as? String,
          let ramp = args["ramp"] as? Int
        else {
          return result(FlutterError(code: "badArguments", message: nil, details: nil))
        }
        Self.run(result) {
          try alarm.schedule(
            at: Date(timeIntervalSince1970: Double(at) / 1000),
            window: (args["window"] as? Int).map { Double($0) / 1000 },
            snooze: Double(snooze) / 1000, snoozeLimit: args["snoozeLimit"] as? Int,
            snoozeUntil: (args["snoozeUntil"] as? Int).map {
              Date(timeIntervalSince1970: Double($0) / 1000)
            },
            look: AlarmLook(title: title, snooze: snoozeLabel, stop: stopLabel),
            tone: AlarmTone(asset: tone, ramp: Double(ramp) / 1000))
        }
      case "ringNow":
        Self.run(result) { try alarm.ringNow() }
      case "snooze":
        alarm.snooze()
        result(nil)
      case "cancel":
        alarm.cancel()
        result(nil)
      case "status":
        result(alarm.status)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  // MARK: The ringing notification

  /// With the app open its own screen rings: the notification goes to the
  /// list only, with its sound when it has one (the tone does not play).
  public func userNotificationCenter(
    _ center: UNUserNotificationCenter, willPresent notification: UNNotification,
    withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
  ) {
    guard InAppAlarm.owns(notification.request) else { return }
    completionHandler(notification.request.content.sound == nil ? [.list] : [.list, .sound])
  }

  public func userNotificationCenter(
    _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
    withCompletionHandler completionHandler: @escaping () -> Void
  ) {
    guard InAppAlarm.owns(response.notification.request) else { return }
    let action = response.actionIdentifier
    DispatchQueue.main.async {
      MainActor.assumeIsolated {
        switch action {
        case InAppAlarm.snoozeAction: InAppAlarm.shared.snoozeFromNotification()
        case InAppAlarm.stopAction: InAppAlarm.shared.stop()
        // A tap on the notification opens the app on its ringing screen.
        default: break
        }
      }
      completionHandler()
    }
  }

  // MARK: Status stream

  public func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink)
    -> FlutterError?
  {
    MainActor.assumeIsolated { InAppAlarm.shared.listen(self) { events($0) } }
    return nil
  }

  public func onCancel(withArguments arguments: Any?) -> FlutterError? {
    MainActor.assumeIsolated { InAppAlarm.shared.unlisten(self) }
    return nil
  }

  private static func run(_ result: FlutterResult, _ work: () throws -> Void) {
    do {
      try work()
      result(nil)
    } catch {
      result(flutterError(error))
    }
  }

  private static func flutterError(_ error: Error) -> FlutterError {
    if let failure = error as? AlarmFailure {
      return FlutterError(code: failure.code, message: failure.message, details: nil)
    }
    return FlutterError(code: "failed", message: String(describing: error), details: nil)
  }
}
