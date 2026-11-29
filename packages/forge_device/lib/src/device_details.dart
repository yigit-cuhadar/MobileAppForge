/// The app and device the app runs on; empty where unknown.
class DeviceDetails {
  const DeviceDetails({
    this.appVersion = '',
    this.platform = '',
    this.osVersion = '',
    this.deviceModel = '',
    this.locale = '',
  });

  /// "1.2.0+14": version and build.
  final String appVersion;

  /// `ios` or `android`.
  final String platform;
  final String osVersion;
  final String deviceModel;

  /// The device's language and region, such as "en-GB".
  final String locale;
}

/// Reads [DeviceDetails]; [PlatformDeviceDetails] is the real one.
abstract interface class DeviceDetailsSource {
  Future<DeviceDetails> read();
}
