import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forge_core/forge_core.dart';
import 'package:forge_device/forge_device.dart';
import 'package:mocktail/mocktail.dart';
import 'package:package_info_plus/package_info_plus.dart';

class MockDeviceInfo extends Mock implements DeviceInfoPlugin {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late MockDeviceInfo device;

  setUp(() {
    device = MockDeviceInfo();
    PackageInfo.setMockInitialValues(
      appName: 'App',
      packageName: 'com.example.app',
      version: '1.2.0',
      buildNumber: '14',
      buildSignature: '',
    );
    TestWidgetsFlutterBinding.instance.platformDispatcher.localeTestValue =
        const Locale('en', 'GB');
  });

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    TestWidgetsFlutterBinding.instance.platformDispatcher
        .clearLocaleTestValue();
  });

  test('reads the app, the iOS version and the machine', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    when(() => device.iosInfo).thenAnswer(
      (_) async => IosDeviceInfo.setMockInitialValues(
        name: 'Phone',
        systemName: 'iOS',
        systemVersion: '26.1',
        model: 'iPhone',
        modelName: 'iPhone 16',
        localizedModel: 'iPhone',
        freeDiskSize: 0,
        totalDiskSize: 0,
        isPhysicalDevice: true,
        isiOSAppOnMac: false,
        isiOSAppOnVision: false,
        physicalRamSize: 0,
        availableRamSize: 0,
        utsname: IosUtsname.setMockInitialValues(
          sysname: '',
          nodename: '',
          release: '',
          version: '',
          machine: 'iPhone17,1',
        ),
      ),
    );

    final details = await PlatformDeviceDetails(device).read();

    expect(details.appVersion, '1.2.0+14');
    expect(details.platform, 'ios');
    expect(details.osVersion, '26.1');
    expect(details.deviceModel, 'iPhone17,1');
    expect(details.locale, 'en-GB');
  });

  test('reads the macOS version and the model', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    when(() => device.macOsInfo).thenAnswer(
      (_) async => MacOsDeviceInfo.setMockInitialValues(
        computerName: 'Mac',
        hostName: '',
        arch: 'arm64',
        model: 'MacBookPro18,3',
        modelName: 'MacBook Pro',
        kernelVersion: '',
        osRelease: 'Version 15.1 (Build 24B83)',
        majorVersion: 15,
        minorVersion: 1,
        patchVersion: 0,
        activeCPUs: 8,
        memorySize: 0,
        cpuFrequency: 0,
        systemGUID: '',
      ),
    );

    final details = await PlatformDeviceDetails(device).read();

    expect(details.platform, 'macos');
    expect(details.osVersion, '15.1.0');
    expect(details.deviceModel, 'MacBookPro18,3');
  });

  test('leaves the OS and model empty on another platform', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;

    final details = await PlatformDeviceDetails(device).read();

    expect(details.platform, 'linux');
    expect(details.osVersion, '');
    expect(details.deviceModel, '');
    verifyZeroInteractions(device);
  });

  test('the module registers the platform reader', () async {
    const DeviceModule().register(sl);
    addTearDown(sl.reset);
    expect(sl<DeviceDetailsSource>(), isA<PlatformDeviceDetails>());
  });
}
