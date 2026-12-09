import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forge_soundscape/forge_soundscape.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('forge_soundscape');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late List<MethodCall> calls;

  setUp(() {
    calls = [];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return null;
    });
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
    debugDefaultTargetPlatformOverride = null;
  });

  test(
    'on Android, starts the service with its notification and stops it',
    () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      const service = PlaybackService();
      await service.start(
        channelName: 'Sounds',
        title: 'Rain',
        text: 'On',
        androidIcon: 'ic_notification',
      );
      await service.stop();
      expect(calls.map((c) => c.method), ['startService', 'stopService']);
      expect(calls.first.arguments, {
        'channel': 'Sounds',
        'title': 'Rain',
        'text': 'On',
        'icon': 'ic_notification',
      });
    },
  );

  test('elsewhere, does nothing', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    const service = PlaybackService();
    await service.start(
      channelName: 'Sounds',
      title: 'Rain',
      androidIcon: 'ic_notification',
    );
    await service.stop();
    expect(calls, isEmpty);
  });

  test('passes on a refusal', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    messenger.setMockMethodCallHandler(
      channel,
      (call) async => throw PlatformException(code: 'notAllowed'),
    );
    await expectLater(
      const PlaybackService().start(
        channelName: 'Sounds',
        title: 'Rain',
        androidIcon: 'ic_notification',
      ),
      throwsA(
        isA<PlatformException>().having((e) => e.code, 'code', 'notAllowed'),
      ),
    );
  });
}
