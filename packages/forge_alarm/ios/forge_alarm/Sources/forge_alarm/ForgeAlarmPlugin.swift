import AlarmCore
import Flutter
import UIKit

/// Channels: `forge_alarm` ("authorization", "requestAuthorization",
/// "schedule" ({at, window, snooze, snoozeLimit, title, stop, snoozeLabel, snoozed,
/// tint}), "ringNow", "snooze", "cancel", "status") and the event channel
/// `forge_alarm/status`, which sends the status at once and on every
/// change. Failures carry the codes of Dart's `AlarmError`.
public class ForgeAlarmPlugin: NSObject, FlutterPlugin, FlutterStreamHandler {
  public static func register(with registrar: FlutterPluginRegistrar) {
    let plugin = ForgeAlarmPlugin()
    registrar.addMethodCallDelegate(
      plugin,
      channel: FlutterMethodChannel(name: "forge_alarm", binaryMessenger: registrar.messenger()))
    FlutterEventChannel(name: "forge_alarm/status", binaryMessenger: registrar.messenger())
      .setStreamHandler(plugin)
    MainActor.assumeIsolated { SystemAlarm.shared.watch() }
  }

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    MainActor.assumeIsolated {
      let alarm = SystemAlarm.shared
      switch call.method {
      case "authorization":
        result(alarm.authorization)
      case "requestAuthorization":
        Self.run(result) { try await alarm.requestAuthorization() }
      case "schedule":
        guard let args = call.arguments as? [String: Any], let at = args["at"] as? Int,
          let snooze = args["snooze"] as? Int, let title = args["title"] as? String,
          let stop = args["stop"] as? String, let snoozeLabel = args["snoozeLabel"] as? String,
          let snoozed = args["snoozed"] as? String, let tint = args["tint"] as? Int
        else {
          return result(FlutterError(code: "badArguments", message: nil, details: nil))
        }
        let look = AlarmLook(
          title: title, stop: stop, snooze: snoozeLabel, snoozed: snoozed,
          tint: UInt32(truncatingIfNeeded: tint))
        Self.run(result) {
          try await alarm.schedule(
            at: Date(timeIntervalSince1970: Double(at) / 1000),
            window: (args["window"] as? Int).map { Double($0) / 1000 },
            snooze: Double(snooze) / 1000, snoozeLimit: args["snoozeLimit"] as? Int, look: look)
          return nil
        }
      case "ringNow":
        Self.run(result) {
          try await alarm.ringNow()
          return nil
        }
      case "snooze":
        do {
          try alarm.snooze()
          result(nil)
        } catch let failure as AlarmFailure {
          result(FlutterError(code: failure.code, message: failure.message, details: nil))
        } catch {
          result(FlutterError(code: "failed", message: String(describing: error), details: nil))
        }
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

  public func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink)
    -> FlutterError?
  {
    MainActor.assumeIsolated {
      SystemAlarm.shared.onChange = { events($0) }
      events(SystemAlarm.shared.status)
    }
    return nil
  }

  public func onCancel(withArguments arguments: Any?) -> FlutterError? {
    MainActor.assumeIsolated { SystemAlarm.shared.onChange = nil }
    return nil
  }

  @MainActor
  private static func run(_ result: @escaping FlutterResult, _ work: @escaping () async throws -> Any?) {
    Task {
      do {
        result(try await work())
      } catch let failure as AlarmFailure {
        result(FlutterError(code: failure.code, message: failure.message, details: nil))
      } catch {
        result(FlutterError(code: "failed", message: String(describing: error), details: nil))
      }
    }
  }
}
