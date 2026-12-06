import Flutter
import UIKit

/// Channel `forge_night_capture`: "microphoneGranted", "requestMicrophone",
/// "start" ({folder}), "stop", "setSoundsMuted" ({muted}), "status",
/// "soundLabels" and "classify" ({logPath}). Failures carry
/// the codes of Dart's `NightCaptureError`.
public class ForgeNightCapturePlugin: NSObject, FlutterPlugin {
  public static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(
      name: "forge_night_capture", binaryMessenger: registrar.messenger())
    registrar.addMethodCallDelegate(ForgeNightCapturePlugin(), channel: channel)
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
