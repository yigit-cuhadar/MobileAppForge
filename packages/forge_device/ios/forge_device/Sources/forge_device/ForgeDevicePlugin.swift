import Flutter
import Foundation

/// Channel `forge_device/backup`: "exclude" with a path sets
/// `isExcludedFromBackup` on that file or folder (`BackupExclusion`).
public class ForgeDevicePlugin: NSObject, FlutterPlugin {
  public static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(
      name: "forge_device/backup", binaryMessenger: registrar.messenger())
    registrar.addMethodCallDelegate(ForgeDevicePlugin(), channel: channel)
  }

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    guard call.method == "exclude" else {
      result(FlutterMethodNotImplemented)
      return
    }
    guard let path = call.arguments as? String else {
      result(FlutterError(code: "bad-args", message: "exclude needs a path", details: nil))
      return
    }
    var url = URL(fileURLWithPath: path)
    var values = URLResourceValues()
    values.isExcludedFromBackup = true
    do {
      try url.setResourceValues(values)
      result(nil)
    } catch {
      result(
        FlutterError(code: "exclude-failed", message: error.localizedDescription, details: nil))
    }
  }
}
