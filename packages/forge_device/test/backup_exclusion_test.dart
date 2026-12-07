import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forge_core/forge_core.dart';
import 'package:forge_device/forge_device.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('forge_device/backup');
  const exclusion = BackupExclusion();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late List<MethodCall> calls;
  late bool fails;

  setUp(() {
    calls = [];
    fails = false;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      if (fails) throw PlatformException(code: 'exclude-failed');
      return null;
    });
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
    debugDefaultTargetPlatformOverride = null;
  });

  test('on iOS excludes the path', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    final result = await exclusion.exclude('/data/app.sqlite');

    expect(result.isOk, isTrue);
    expect(calls.single.method, 'exclude');
    expect(calls.single.arguments, '/data/app.sqlite');
  });

  test('on iOS a native failure is a failure, not a throw', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    fails = true;
    final result = await exclusion.exclude('/data/app.sqlite');

    expect(result.failureOrNull, isA<Failure>());
  });

  test('on Android does nothing', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    final result = await exclusion.exclude('/data/app.sqlite');

    expect(result.isOk, isTrue);
    expect(calls, isEmpty);
  });
}
