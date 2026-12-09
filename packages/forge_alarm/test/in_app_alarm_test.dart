import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forge_alarm/forge_alarm.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('forge_alarm');
  const events = EventChannel('forge_alarm/status');
  const alarm = InAppAlarm();
  const look = AlarmLook(
    title: 'Wake up',
    snooze: 'Snooze',
    stop: 'Stop',
    channel: 'Alarm',
    androidIcon: 'ic_notification',
  );
  const tone = AlarmTone(asset: 'assets/tone.wav', ramp: Duration(seconds: 45));
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late List<MethodCall> calls;
  late Object? Function(MethodCall call) answer;
  final at = DateTime.utc(2026, 12, 6, 4, 30);

  setUp(() {
    calls = [];
    answer = (_) => null;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return answer(call);
    });
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
    messenger.setMockStreamHandler(events, null);
    debugDefaultTargetPlatformOverride = null;
  });

  for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
    group('on ${platform.name}', () {
      setUp(() => debugDefaultTargetPlatformOverride = platform);

      test('schedule passes the time, window, snooze, look and tone', () async {
        await alarm.schedule(
          at: at,
          window: const Duration(minutes: 30),
          snooze: const Duration(minutes: 9),
          snoozeLimit: 3,
          snoozeUntil: at.add(const Duration(hours: 1)),
          look: look,
          tone: tone,
        );
        expect(calls.single.method, 'schedule');
        expect(calls.single.arguments, {
          'at': at.millisecondsSinceEpoch,
          'window': 1800000,
          'snooze': 540000,
          'snoozeLimit': 3,
          'snoozeUntil': at.millisecondsSinceEpoch + 3600000,
          'title': 'Wake up',
          'snoozeLabel': 'Snooze',
          'stopLabel': 'Stop',
          'channel': 'Alarm',
          'icon': 'ic_notification',
          'tone': 'assets/tone.wav',
          'ramp': 45000,
        });
      });

      test('a tone rises over a minute by default', () {
        expect(const AlarmTone(asset: 'a').ramp, const Duration(minutes: 1));
      });

      test('a plain time has no window', () async {
        await alarm.schedule(
          at: at,
          snooze: const Duration(minutes: 9),
          look: look,
          tone: tone,
        );
        expect((calls.single.arguments as Map)['window'], isNull);
        expect((calls.single.arguments as Map)['snoozeLimit'], isNull);
        expect((calls.single.arguments as Map)['snoozeUntil'], isNull);
      });

      test('notifications reads the permission by name', () async {
        answer = (_) => 'denied';
        expect(await alarm.notifications(), AlarmNotifications.denied);
        answer = (_) => 'authorized';
        expect(
          await alarm.requestNotifications(),
          AlarmNotifications.authorized,
        );
        expect(calls.map((c) => c.method), [
          'notifications',
          'requestNotifications',
        ]);
      });

      test('openSettings opens the app settings page', () async {
        await alarm.openSettings();
        expect(calls.single.method, 'openSettings');
      });

      test('status reads every field', () async {
        answer = (_) => {
          'state': 'snoozed',
          'at': at.millisecondsSinceEpoch,
          'window': 1200000,
          'rangAt': at.millisecondsSinceEpoch - 60000,
          'snoozes': 2,
          'canSnooze': false,
          'ringsAgainAt': at.millisecondsSinceEpoch + 300000,
          'snooze': 300000,
          'snoozeUntil': at.millisecondsSinceEpoch + 3600000,
        };
        expect(
          await alarm.status(),
          AlarmStatus(
            state: AlarmState.snoozed,
            at: at.toLocal(),
            window: const Duration(minutes: 20),
            rangAt: at.subtract(const Duration(minutes: 1)).toLocal(),
            snoozes: 2,
            ringsAgainAt: at.add(const Duration(minutes: 5)).toLocal(),
            snooze: const Duration(minutes: 5),
            snoozeUntil: at.add(const Duration(hours: 1)).toLocal(),
          ),
        );
      });

      test('a ringing alarm may offer snooze', () async {
        answer = (_) => {
          'state': 'alerting',
          'at': at.millisecondsSinceEpoch,
          'snoozes': 0,
          'canSnooze': true,
        };
        expect((await alarm.status()).canSnooze, isTrue);
      });

      test('no alarm is the none status', () async {
        answer = (_) => {'state': 'none', 'snoozes': 0};
        expect(await alarm.status(), AlarmStatus.none);
      });

      test('listeners share one native stream', () async {
        var listens = 0;
        late MockStreamHandlerEventSink native;
        messenger.setMockStreamHandler(
          events,
          MockStreamHandler.inline(
            onListen: (_, sink) {
              listens++;
              native = sink;
              sink.success({'state': 'none', 'snoozes': 0});
            },
          ),
        );
        final first = <AlarmState>[];
        final second = <AlarmState>[];
        final a = alarm.changes.listen((s) => first.add(s.state));
        await pumpEventQueue();
        final b = alarm.changes.listen((s) => second.add(s.state));
        await pumpEventQueue();
        native.success({
          'state': 'alerting',
          'at': at.millisecondsSinceEpoch,
          'rangAt': at.millisecondsSinceEpoch,
          'snoozes': 0,
        });
        await pumpEventQueue();
        await a.cancel();
        native.success({'state': 'stopped', 'snoozes': 0});
        await pumpEventQueue();
        expect(listens, 1);
        expect(first, [AlarmState.none, AlarmState.alerting]);
        expect(second, [
          AlarmState.none,
          AlarmState.alerting,
          AlarmState.stopped,
        ]);
        await b.cancel();
      });

      test(
        'a listen while the last cancel completes keeps its stream',
        () async {
          var listens = 0;
          var cancels = 0;
          late MockStreamHandlerEventSink native;
          messenger.setMockStreamHandler(
            events,
            MockStreamHandler.inline(
              onListen: (_, sink) {
                listens++;
                native = sink;
              },
              onCancel: (_) => cancels++,
            ),
          );
          final first = alarm.changes.listen((_) {});
          await pumpEventQueue();
          final cancelling = first.cancel();
          final second = <AlarmState>[];
          final b = alarm.changes.listen((s) => second.add(s.state));
          await cancelling;
          await pumpEventQueue();
          native.success({'state': 'none', 'snoozes': 0});
          await pumpEventQueue();
          await b.cancel();
          await pumpEventQueue();
          expect(second, [AlarmState.none]);
          expect(listens, 2);
          expect(cancels, 2, reason: 'the second native stream is cancelled');
        },
      );

      test('ringNow, snooze and cancel call through', () async {
        await alarm.ringNow();
        await alarm.snooze();
        await alarm.cancel();
        expect(calls.map((c) => c.method), ['ringNow', 'snooze', 'cancel']);
      });

      for (final code in [AlarmError.noAlarm, AlarmError.failed]) {
        test('a ${code.name} failure is an AlarmException', () async {
          answer = (_) =>
              throw PlatformException(code: code.name, message: 'm');
          await expectLater(
            alarm.ringNow(),
            throwsA(
              isA<AlarmException>()
                  .having((e) => e.code, 'code', code)
                  .having((e) => e.message, 'message', 'm'),
            ),
          );
        });
      }

      test('another failure stays a PlatformException', () async {
        answer = (_) => throw PlatformException(code: 'badArguments');
        await expectLater(alarm.ringNow(), throwsA(isA<PlatformException>()));
      });
    });
  }

  group('elsewhere', () {
    setUp(() => debugDefaultTargetPlatformOverride = TargetPlatform.macOS);

    test('notifications are unsupported', () async {
      expect(await alarm.notifications(), AlarmNotifications.unsupported);
      expect(
        await alarm.requestNotifications(),
        AlarmNotifications.unsupported,
      );
    });

    test('schedule and ringNow throw unsupported', () async {
      final unsupported = throwsA(
        isA<AlarmException>().having(
          (e) => e.code,
          'code',
          AlarmError.unsupported,
        ),
      );
      await expectLater(
        alarm.schedule(at: at, snooze: Duration.zero, look: look, tone: tone),
        unsupported,
      );
      await expectLater(alarm.ringNow(), unsupported);
    });

    test('status is none, changes empty and cancel does nothing', () async {
      expect(await alarm.status(), AlarmStatus.none);
      expect(await alarm.changes.isEmpty, isTrue);
      await alarm.cancel();
      expect(calls, isEmpty);
    });
  });
}
