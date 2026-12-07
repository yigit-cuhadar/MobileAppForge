/// The app version, platform, OS version, device model and locale the app
/// runs on, read afresh on each call (forge_support attaches them to
/// feedback), and files kept out of the device's own backup.
///
/// Register `DeviceModule()` (no arguments) before the modules that read
/// [DeviceDetailsSource] or [BackupExclusion]; it registers
/// [PlatformDeviceDetails], over device_info_plus and package_info_plus,
/// as that source in `sl`, and [BackupExclusion]. Tests give their own
/// [DeviceDetailsSource] and mock [BackupExclusion].
///
/// [DeviceDetails] holds strings, empty where unknown: off iOS and Android
/// the OS version and model stay empty. On iOS the model is the hardware
/// identifier (`utsname.machine`, such as "iPhone15,2"), not a marketing
/// name; on Android it is the manufacturer and model. The app version
/// reads "version+build".
///
/// [BackupExclusion] acts on iOS only; an Android app leaves its files out
/// of Auto Backup in its manifest's backup rules.
///
/// No setup outside Dart.
library;

export 'src/backup_exclusion.dart';
export 'src/device_details.dart';
export 'src/device_module.dart';
export 'src/platform_device_details.dart';
