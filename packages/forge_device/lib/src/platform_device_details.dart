import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:package_info_plus/package_info_plus.dart';

import 'device_details.dart';

/// [DeviceDetailsSource] over the device and package info plugins.
class PlatformDeviceDetails implements DeviceDetailsSource {
  const PlatformDeviceDetails(this._device);

  final DeviceInfoPlugin _device;

  @override
  Future<DeviceDetails> read() async {
    final app = await PackageInfo.fromPlatform();
    final (os, model) = switch (defaultTargetPlatform) {
      TargetPlatform.iOS => await _device.iosInfo.then(
        (ios) => (ios.systemVersion, ios.utsname.machine),
      ),
      TargetPlatform.android => await _device.androidInfo.then(
        (android) => (
          android.version.release,
          '${android.manufacturer} ${android.model}',
        ),
      ),
      TargetPlatform.macOS => await _device.macOsInfo.then(
        (mac) => (
          '${mac.majorVersion}.${mac.minorVersion}.${mac.patchVersion}',
          mac.model,
        ),
      ),
      _ => ('', ''),
    };
    return DeviceDetails(
      appVersion: '${app.version}+${app.buildNumber}',
      platform: defaultTargetPlatform.name.toLowerCase(),
      osVersion: os,
      deviceModel: model,
      locale: WidgetsBinding.instance.platformDispatcher.locale.toLanguageTag(),
    );
  }
}
