import Flutter
import NightCaptureCore
import UIKit

/// Channel `forge_night_capture`: "microphoneGranted", "requestMicrophone",
/// "start" ({folder}), "stop", "setSoundsMuted" ({muted}), "status",
/// "soundLabels", "setSoundModel" ({id, path}, or none for Apple's),
/// "classify" ({logPath}), "listen" ({id}) and "cancel" ({id}). Failures carry the codes of Dart's `NightCaptureError`.
///
/// While listening it calls Dart's "heard" ({id, level, kinds}, kinds a
/// map of `SoundKind` raw values to confidences) and, if the
/// listening stops on its own, "listenEnded" ({id, code, message}). Dart
/// answers "heard" with true only for a listening it still has: any other
/// answer (an engine after a hot restart, a cancelled id) stops the
/// listening.
public class ForgeNightCapturePlugin: NSObject, FlutterPlugin {
  public static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(
      name: "forge_night_capture", binaryMessenger: registrar.messenger())
    registrar.addMethodCallDelegate(ForgeNightCapturePlugin(channel: channel), channel: channel)
  }

  private let channel: FlutterMethodChannel

  init(channel: FlutterMethodChannel) {
    self.channel = channel
  }

  public func detachFromEngine(for registrar: FlutterPluginRegistrar) {
    MainActor.assumeIsolated { NightCapture.shared.stopAnyListening() }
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
          try NightCapture.shared.classify(logPath: logPath) { result(nil) }
        case "status":
          result(NightCapture.shared.status())
        case "soundLabels":
          result(try NightCapture.soundLabels())
        case "setSoundModel":
          let arguments = call.arguments as? [String: Any]
          if let id = arguments?["id"] as? String, let path = arguments?["path"] as? String {
            NightCapture.shared.setSoundModel(id: id, path: path)
          } else {
            NightCapture.shared.useBuiltInSoundModel()
          }
          result(nil)
        case "listen":
          guard let id = (call.arguments as? [String: Any])?["id"] as? String else {
            return result(FlutterError(code: "badArguments", message: "No id", details: nil))
          }
          try listen(id: id)
          result(nil)
        case "cancel":
          guard let id = (call.arguments as? [String: Any])?["id"] as? String else {
            return result(FlutterError(code: "badArguments", message: "No id", details: nil))
          }
          NightCapture.shared.stopListening(id: id)
          result(nil)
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

  @MainActor private func listen(id: String) throws {
    let channel = channel
    try NightCapture.shared.listen(id: id) { level, kinds in
      let named = Dictionary(uniqueKeysWithValues: kinds.map { ($0.key.rawValue, $0.value) })
      channel.invokeMethod(
        "heard", arguments: ["id": id, "level": level, "kinds": named]
      ) { answer in
        guard answer as? Bool != true else { return }
        MainActor.assumeIsolated { NightCapture.shared.stopListening(id: id) }
      }
    } failed: { error in
      channel.invokeMethod(
        "listenEnded", arguments: ["id": id, "code": error.code, "message": error.message])
    }
  }
}
