import Flutter
import NightCaptureCore
import UIKit

/// Channel `forge_night_capture`: "microphoneGranted", "requestMicrophone",
/// "start" ({folder}), "stop", "setSoundsMuted" ({muted}), "status",
/// "soundLabels" and "classify" ({logPath}). Failures carry
/// the codes of Dart's `NightCaptureError`.
///
/// Event channel `forge_night_capture/listen`: while listened to, events
/// {level, kind} (kind a `SoundKind` raw value or null). A start that is
/// refused or fails, or listening that stops, is an error event followed
/// by the end of the stream.
public class ForgeNightCapturePlugin: NSObject, FlutterPlugin {
  public static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(
      name: "forge_night_capture", binaryMessenger: registrar.messenger())
    registrar.addMethodCallDelegate(ForgeNightCapturePlugin(), channel: channel)
    FlutterEventChannel(name: "forge_night_capture/listen", binaryMessenger: registrar.messenger())
      .setStreamHandler(ListenStream())
  }

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    MainActor.assumeIsolated {
      do {
        switch call.method {
        case "microphoneGranted":
          result(NightCapture.microphoneGranted)
        case "requestMicrophone":
          NightCapture.requestMicrophone { result($0) }
        case "start":
          guard let folder = (call.arguments as? [String: Any])?["folder"] as? String else {
            return result(FlutterError(code: "badArguments", message: "No folder", details: nil))
          }
          result(try NightCapture.shared.start(folder: folder))
        case "stop":
          NightCapture.shared.stop { result(nil) }
        case "setSoundsMuted":
          guard let muted = (call.arguments as? [String: Any])?["muted"] as? Bool else {
            return result(FlutterError(code: "badArguments", message: "No muted", details: nil))
          }
          NightCapture.shared.setSoundsMuted(muted)
          result(nil)
        case "classify":
          guard let logPath = (call.arguments as? [String: Any])?["logPath"] as? String else {
            return result(FlutterError(code: "badArguments", message: "No logPath", details: nil))
          }
          NightCapture.shared.classify(logPath: logPath) { result(nil) }
        case "status":
          result(NightCapture.shared.status())
        case "soundLabels":
          result(try NightCapture.soundLabels())
        default:
          result(FlutterMethodNotImplemented)
        }
      } catch let error as CaptureError {
        result(FlutterError(code: error.code, message: error.message, details: nil))
      } catch {
        result(
          FlutterError(
            code: CaptureError.audioUnavailable("").code, message: error.localizedDescription,
            details: nil))
      }
    }
  }
}

private final class ListenStream: NSObject, FlutterStreamHandler {
  func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink)
    -> FlutterError?
  {
    // Dart reports an error returned here outside the stream: it goes in
    // the stream instead.
    func end(_ error: CaptureError) {
      events(FlutterError(code: error.code, message: error.message, details: nil))
      events(FlutterEndOfEventStream)
    }
    MainActor.assumeIsolated {
      do {
        try NightCapture.shared.listen(
          emit: { level, kind in
            let name: Any = kind?.rawValue ?? NSNull()
            events(["level": level, "kind": name])
          },
          failed: end)
      } catch let error as CaptureError {
        end(error)
      } catch {
        end(.audioUnavailable(error.localizedDescription))
      }
    }
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    MainActor.assumeIsolated { NightCapture.shared.stopListening() }
    return nil
  }
}
