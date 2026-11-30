/// The app version, platform, OS version, device model and locale the app
/// runs on, read afresh on each call (forge_support attaches them to
/// feedback).
///
/// Register `DeviceModule()` (no arguments) before the modules that read
/// [DeviceDetailsSource]; it registers [PlatformDeviceDetails], over
/// device_info_plus and package_info_plus, as that source in `sl`. Tests
/// give their own [DeviceDetailsSource].
///
/// [DeviceDetails] holds strings, empty where unknown: off iOS and Android
/// the OS version and model stay empty. On iOS the model is the hardware
/// identifier (`utsname.machine`, such as "iPhone15,2"), not a marketing
/// name; on Android it is the manufacturer and model. The app version
/// reads "version+build".
///
/// No setup outside Dart.
library;

export 'src/device_details.dart';
export 'src/device_module.dart';
export 'src/platform_device_details.dart';
