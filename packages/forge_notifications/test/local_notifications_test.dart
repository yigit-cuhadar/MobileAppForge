import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forge_core/forge_core.dart';
import 'package:forge_notifications/forge_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

const _pluginChannel = MethodChannel(
  'dexterous.com/flutter/local_notifications',
);

/// The native side of the plugin: records calls and keeps pending state.
class FakeNative {
  final calls = <MethodCall>[];
  final pending = <int, String>{};
  Map<String, Object?>? launch;
  var exactAllowed = true;
  var enabled = true;
  var settingsOpen = true;
  Map<String, bool> iosPermissions = {};

  /// Fails the given method from its [failAfter]th call on.
  String? failing;
  var failAfter = 0;

  Iterable<MethodCall> named(String method) =>
      calls.where((call) => call.method == method);

  Future<Object?> handle(MethodCall call) async {
    calls.add(call);
    if (call.method == failing && failAfter-- <= 0) {
      throw PlatformException(code: 'boom', message: 'native failure');
    }
    final args = call.arguments;
    switch (call.method) {
      case 'initialize':
        return true;
      case 'getNotificationAppLaunchDetails':
        return launch;
      case 'zonedSchedule':
        pending[args['id'] as int] = args['payload'] as String;
      case 'cancel':
        pending.remove(args is Map ? args['id'] : args);
      case 'cancelAll':
        pending.clear();
      case 'pendingNotificationRequests':
        return [
          for (final MapEntry(:key, :value) in pending.entries)
            {'id': key, 'title': 'T', 'body': 'B', 'payload': value},
        ];
      case 'areNotificationsEnabled':
        return enabled;
      case 'requestNotificationsPermission':
        return enabled = true;
      case 'canScheduleExactNotifications':
        return exactAllowed;
      case 'requestExactAlarmsPermission':
        return exactAllowed = true;
      case 'checkPermissions':
        return iosPermissions;
      case 'requestPermissions':
        return true;
      case 'openAppNotificationSettings':
        return settingsOpen;
    }
    return null;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  // Wednesday 11 November 2026, 10:00 in Berlin.
  final now = DateTime.utc(2026, 11, 11, 9);
  const channel = NotificationChannel(
    id: 'reminders',
    name: 'Reminders',
    description: 'Daily reminders',
    importance: Importance.high,
  );
  const countdownChannel = NotificationChannel(
    id: 'timer',
    name: 'Timer',
    description: 'The running timer',
    importance: Importance.defaultImportance,
  );

  late FakeNative native;
  late String deviceZone;
  late LocalNotifications notifications;
  late List<String?> taps;

  Future<T> at<T>(Future<T> Function() body) =>
      withClock(Clock.fixed(now), body);

  void usePlatform(TargetPlatform platform) {
    debugDefaultTargetPlatformOverride = platform;
    FlutterLocalNotificationsPlatform.instance = platform == TargetPlatform.iOS
        ? IOSFlutterLocalNotificationsPlugin()
        : AndroidFlutterLocalNotificationsPlugin();
  }

  setUp(() {
    native = FakeNative();
    deviceZone = 'Europe/Berlin';
    taps = [];
    messenger.setMockMethodCallHandler(_pluginChannel, native.handle);
    messenger.setMockMethodCallHandler(
      const MethodChannel('flutter_timezone'),
      (_) async => deviceZone,
    );
    usePlatform(TargetPlatform.android);
    notifications = LocalNotifications(
      channel: channel,
      androidIcon: 'ic_notification',
    );
  });

  tearDown(() => debugDefaultTargetPlatformOverride = null);

  Future<Result<LocalTimeZone>> init() => notifications.init(onTap: taps.add);

  Future<void> tap(String payload) => messenger.handlePlatformMessage(
    _pluginChannel.name,
    _pluginChannel.codec.encodeMethodCall(
      MethodCall('didReceiveNotificationResponse', {
        'notificationId': 1,
        'payload': payload,
        'notificationResponseType': 0,
      }),
    ),
    (_) {},
  );

  Map<String, Object?> launchedBy(String payload) => {
    'notificationLaunchedApp': true,
    'notificationResponse': {
      'notificationId': 1,
      'payload': payload,
      'notificationResponseType': 0,
    },
  };

  List<int> scheduledIds() => [
    for (final call in native.named('zonedSchedule'))
      call.arguments['id'] as int,
  ];

  group('init', () {
    test('passes the icon and asks for no permission on Android', () async {
      await init();

      expect(native.named('initialize').single.arguments, {
        'defaultIcon': 'ic_notification',
      });
    });

    test('creates the channel on Android, asking no permission', () async {
      await init();

      final created = native.named('createNotificationChannel').single;
      final args = created.arguments as Map;
      expect(args['id'], 'reminders');
      expect(args['name'], 'Reminders');
      expect(args['description'], 'Daily reminders');
      expect(args['importance'], Importance.high.value);
      expect(args['playSound'], isTrue);
      expect(native.named('requestNotificationsPermission'), isEmpty);
    });

    test('creates a countdown channel without sound or vibration', () async {
      notifications = LocalNotifications(
        channel: channel,
        countdownChannel: countdownChannel,
        androidIcon: 'ic_notification',
      );

      await init();

      final created = [
        for (final call in native.named('createNotificationChannel'))
          call.arguments as Map,
      ];
      expect([for (final c in created) c['id']], ['reminders', 'timer']);
      expect(created.last['importance'], Importance.defaultImportance.value);
      expect(created.last['playSound'], isFalse);
      expect(created.last['enableVibration'], isFalse);
    });

    test('creates the other channels after the app channel', () async {
      notifications = LocalNotifications(
        channel: channel,
        otherChannels: const [
          NotificationChannel(
            id: 'news',
            name: 'News',
            description: 'What is new',
            importance: Importance.defaultImportance,
            vibrate: false,
          ),
        ],
        countdownChannel: countdownChannel,
        androidIcon: 'ic_notification',
      );

      await init();

      final created = [
        for (final call in native.named('createNotificationChannel'))
          call.arguments as Map,
      ];
      expect(
        [for (final c in created) c['id']],
        ['reminders', 'news', 'timer'],
      );
      expect(created[1]['name'], 'News');
      expect(created[1]['description'], 'What is new');
      expect(created[1]['importance'], Importance.defaultImportance.value);
      expect(created[1]['playSound'], isTrue);
      expect(created[1]['enableVibration'], isFalse);
    });

    test('a failed channel creation is logged, not a failed init', () async {
      native.failing = 'createNotificationChannel';
      native.launch = launchedBy('item/1');

      final result = await init();
      final shown = await notifications.show(1, title: 'T', body: 'B');

      expect(result.isOk, isTrue);
      expect(shown.isOk, isTrue);
      expect(taps, ['item/1']);
    });

    test('creates no channel on iOS', () async {
      usePlatform(TargetPlatform.iOS);

      await init();

      expect(native.named('createNotificationChannel'), isEmpty);
    });

    test('asks for no permission at start on iOS', () async {
      usePlatform(TargetPlatform.iOS);

      await init();

      final args = native.named('initialize').single.arguments as Map;
      expect(args['requestAlertPermission'], isFalse);
      expect(args['requestBadgePermission'], isFalse);
      expect(args['requestSoundPermission'], isFalse);
      expect(args['requestProvisionalPermission'], isFalse);
    });

    test('reports the launching tap once, then every later tap', () async {
      native.launch = launchedBy('item/1');

      await init();
      await tap('rest');
      await tap('');
      await init();

      expect(taps, ['item/1', 'rest', null]);
    });

    test('a throwing onTap does not fail init', () async {
      native.launch = launchedBy('item/1');

      final result = await notifications.init(
        onTap: (_) => throw StateError('app bug'),
      );

      expect(result.isOk, isTrue);
    });

    test('returns the device time zone', () async {
      final result = await init();

      expect(
        result.valueOrNull,
        const LocalTimeZone('Europe/Berlin', known: true, changed: true),
      );
      expect(tz.local.name, 'Europe/Berlin');
    });

    test('falls back to UTC for an unknown zone and says so', () async {
      deviceZone = 'Mars/Olympus';

      final result = await init();

      expect(result.valueOrNull?.known, isFalse);
      expect(tz.local, tz.UTC);
    });
  });

  test('refreshTimeZone reports whether the zone changed', () async {
    await init();

    final same = await notifications.refreshTimeZone();
    deviceZone = 'America/New_York';
    final moved = await notifications.refreshTimeZone();

    expect(same.valueOrNull?.changed, isFalse);
    expect(
      moved.valueOrNull,
      const LocalTimeZone('America/New_York', known: true, changed: true),
    );
    expect(tz.local.name, 'America/New_York');
  });

  test('calls before init fail clearly', () async {
    final result = await notifications.show(1, title: 'T', body: 'B');

    expect(result.failureOrNull, isA<UnknownFailure>());
    expect(result.failureOrNull!.message, contains('init'));
    expect(native.calls, isEmpty);
  });

  test('show posts to the configured channel', () async {
    await init();

    await notifications.show(1, title: 'T', body: 'B', payload: 'p');

    final args = native.named('show').single.arguments as Map;
    expect(
      [args['id'], args['title'], args['body'], args['payload']],
      [1, 'T', 'B', 'p'],
    );
    final details = args['platformSpecifics'] as Map;
    expect(details['channelId'], 'reminders');
    expect(details['channelName'], 'Reminders');
    expect(details['channelDescription'], 'Daily reminders');
    expect(details['importance'], Importance.high.value);
  });

  group('sound', () {
    const chime = NotificationChannel(
      id: 'rest_chime',
      name: 'Rest timer',
      description: 'When a rest is over',
      importance: Importance.high,
      sound: NotificationSound('chime'),
    );
    const quiet = NotificationChannel(
      id: 'rest_silent',
      name: 'Rest timer, silent',
      description: 'When a rest is over',
      importance: Importance.high,
      sound: NotificationSound.silent,
    );

    Map<Object?, Object?> details(String method) =>
        (native.named(method).single.arguments as Map)['platformSpecifics']
            as Map;

    test('show posts to the sound channel with its bundled sound', () async {
      await init();

      await notifications.show(1, title: 'T', body: 'B', channel: chime);

      final android = details('show');
      expect(android['channelId'], 'rest_chime');
      expect(android['channelName'], 'Rest timer');
      expect(android['playSound'], isTrue);
      expect(android['sound'], 'chime');
      // A raw resource (AndroidNotificationSoundSource.rawResource).
      expect(android['soundSource'], 0);
    });

    test('a silent channel plays no sound', () async {
      await init();

      await notifications.show(1, title: 'T', body: 'B', channel: quiet);

      final android = details('show');
      expect(android['channelId'], 'rest_silent');
      expect(android['playSound'], isFalse);
      expect(android.containsKey('sound'), isFalse);
    });

    test('a channel without vibration stays still, others vibrate', () async {
      const off = NotificationChannel(
        id: 'rest_off',
        name: 'Rest timer, off',
        description: 'When a rest is over',
        importance: Importance.high,
        sound: NotificationSound.silent,
        vibrate: false,
      );
      notifications = LocalNotifications(
        channel: off,
        androidIcon: 'ic_notification',
      );
      await init();

      await notifications.show(1, title: 'T', body: 'B', channel: quiet);
      await notifications.show(2, title: 'T', body: 'B');

      final created =
          native.named('createNotificationChannel').single.arguments as Map;
      expect(created['playSound'], isFalse);
      expect(created['enableVibration'], isFalse);
      final shown = [
        for (final call in native.named('show'))
          (call.arguments as Map)['platformSpecifics'] as Map,
      ];
      expect(shown.first['enableVibration'], isTrue);
      expect(shown.last['channelId'], 'rest_off');
      expect(shown.last['enableVibration'], isFalse);
    });

    test('scheduleIn carries the channel and its sound', () async {
      await init();

      await at(
        () => notifications.scheduleIn(
          7,
          const Duration(seconds: 90),
          title: 'Rest is over',
          body: 'Next set',
          channel: chime,
        ),
      );

      final android = details('zonedSchedule');
      expect(android['channelId'], 'rest_chime');
      expect(android['sound'], 'chime');
    });

    test('without a channel the app channel keeps the system sound', () async {
      await init();

      await notifications.show(1, title: 'T', body: 'B');

      final android = details('show');
      expect(android['channelId'], 'reminders');
      expect(android['playSound'], isTrue);
      expect(android.containsKey('sound'), isFalse);
    });

    test('the app channel is created with its sound', () async {
      notifications = LocalNotifications(
        channel: chime,
        androidIcon: 'ic_notification',
      );

      await init();

      final args =
          native.named('createNotificationChannel').single.arguments as Map;
      expect(args['playSound'], isTrue);
      expect(args['sound'], 'chime');
    });

    test('on iOS a bundled sound is its .caf file, silent none', () async {
      usePlatform(TargetPlatform.iOS);
      await init();

      await notifications.show(1, title: 'T', body: 'B', channel: chime);
      await at(
        () => notifications.scheduleAt(
          2,
          now.add(const Duration(minutes: 1)),
          title: 'T',
          body: 'B',
          channel: quiet,
        ),
      );
      await notifications.show(3, title: 'T', body: 'B');

      final shown = [
        for (final call in native.named('show'))
          (call.arguments as Map)['platformSpecifics'] as Map,
      ];
      expect(shown.first['presentSound'], isTrue);
      expect(shown.first['sound'], 'chime.caf');
      final silent = details('zonedSchedule');
      expect(silent['presentSound'], isFalse);
      expect(silent['sound'], isNull);
      expect(shown.last['sound'], isNull);
    });

    test(
      'on iOS a channel kept out of front hides it, keeping its sound',
      () async {
        const behind = NotificationChannel(
          id: 'rest_chime',
          name: 'Rest timer',
          description: 'When a rest is over',
          importance: Importance.high,
          sound: NotificationSound('chime'),
          inFront: false,
        );
        usePlatform(TargetPlatform.iOS);
        await init();

        await at(
          () => notifications.scheduleAt(
            1,
            now.add(const Duration(minutes: 1)),
            title: 'T',
            body: 'B',
            channel: behind,
          ),
        );
        await notifications.show(2, title: 'T', body: 'B', channel: chime);

        final hidden = details('zonedSchedule');
        expect(hidden['presentAlert'], isFalse);
        expect(hidden['presentBanner'], isFalse);
        expect(hidden['presentList'], isFalse);
        expect(hidden['presentSound'], isFalse);
        expect(hidden['sound'], 'chime.caf');
        final shown = details('show');
        expect(shown['presentAlert'], isNot(isFalse));
        expect(shown['presentBanner'], isNot(isFalse));
      },
    );
  });

  test('the plugin rejects an id beyond 32 bits', () async {
    await init();

    final result = await notifications.show(1 << 32, title: 'T', body: 'B');

    expect(result.failureOrNull, isA<ValidationFailure>());
  });

  group('one-off', () {
    test('scheduleIn rounds up to the next whole second, exactly', () async {
      await init();

      final result = await at(
        () => notifications.scheduleIn(
          7,
          const Duration(milliseconds: 1500),
          title: 'Rest is over',
          body: 'Next set',
          payload: 'rest',
        ),
      );

      expect(result.isOk, isTrue);
      final args = native.named('zonedSchedule').single.arguments as Map;
      expect(args['id'], 7);
      expect(args['scheduledDateTime'], '2026-11-11T10:00:02');
      expect(args['timeZoneName'], 'Europe/Berlin');
      expect(args['platformSpecifics']['scheduleMode'], 'exactAllowWhileIdle');
      expect(args.containsKey('matchDateTimeComponents'), isFalse);
    });

    test('a sub-second delay is still scheduled in the future', () async {
      await init();

      final result = await at(
        () => notifications.scheduleIn(
          7,
          const Duration(milliseconds: 10),
          title: 'T',
          body: 'B',
        ),
      );

      expect(result.isOk, isTrue);
      expect(
        native.named('zonedSchedule').single.arguments['scheduledDateTime'],
        '2026-11-11T10:00:01',
      );
    });

    test('falls back to inexact alarms without the exact permission', () async {
      await init();
      native.exactAllowed = false;

      await at(
        () => notifications.scheduleIn(
          7,
          const Duration(minutes: 1),
          title: 'T',
          body: 'B',
        ),
      );

      expect(
        native
            .named('zonedSchedule')
            .single
            .arguments['platformSpecifics']['scheduleMode'],
        'inexactAllowWhileIdle',
      );
    });

    test('scheduling in the past is a validation failure', () async {
      await init();

      final result = await at(
        () => notifications.scheduleAt(
          7,
          now.subtract(const Duration(seconds: 1)),
          title: 'T',
          body: 'B',
        ),
      );

      expect(result.failureOrNull, isA<ValidationFailure>());
      expect(native.named('zonedSchedule'), isEmpty);
    });
  });

  test('scheduleWeekly repeats on the weekday at local time', () async {
    await init();

    await at(
      () => notifications.scheduleWeekly(
        3,
        weekday: DateTime.monday,
        time: const ClockTime(7, 0),
        title: 'T',
        body: 'B',
      ),
    );

    final args = native.named('zonedSchedule').single.arguments as Map;
    expect(args['id'], 3);
    expect(args['scheduledDateTime'], '2026-11-16T07:00:00');
    expect(
      args['matchDateTimeComponents'],
      DateTimeComponents.dayOfWeekAndTime.index,
    );
  });

  group('scheduleEvery', () {
    Future<Result<void>> every({
      DateTime? first,
      int weeks = 2,
      String payload = 'p',
    }) => at(
      () => notifications.scheduleEvery(
        100,
        first: first ?? DateTime.utc(2026, 11, 1, 8),
        weeks: weeks,
        title: 'T',
        body: 'B',
        payload: payload,
      ),
    );

    test('pre-schedules a multi-week series under its own ids', () async {
      await init();

      await every();

      // 1 November is occurrence 0, so 15 November (101) is next.
      expect(scheduledIds(), [
        for (var k = 1; k <= seriesLength; k++) 100 + k % seriesLength,
      ]);
      final first = native.named('zonedSchedule').first.arguments as Map;
      expect(first['scheduledDateTime'], '2026-11-15T09:00:00');
      expect(first.containsKey('matchDateTimeComponents'), isFalse);
    });

    test('re-applying is idempotent and keeps shown notifications', () async {
      await init();
      await every();
      final pendingBefore = Map.of(native.pending);
      native.calls.clear();

      await every();

      expect(native.pending, pendingBefore);
      expect(native.named('cancel'), isEmpty);
    });

    test('a weekly series starting within a week repeats natively', () async {
      await init();
      await every(first: DateTime.utc(2026, 12, 2, 8), weeks: 1);
      native.calls.clear();

      await every(first: DateTime.utc(2026, 11, 14, 8), weeks: 1);

      final args = native.named('zonedSchedule').single.arguments as Map;
      expect(args['id'], 100);
      expect(args['scheduledDateTime'], '2026-11-14T09:00:00');
      expect(
        args['matchDateTimeComponents'],
        DateTimeComponents.dayOfWeekAndTime.index,
      );
      // Only the leftover pending occurrences are cancelled.
      expect(native.pending.keys, [100]);
      expect(native.named('cancel'), hasLength(seriesLength - 1));
    });

    test('a weekly series three weeks out does not fire early', () async {
      await init();

      await every(first: DateTime.utc(2026, 12, 2, 8), weeks: 1);

      final calls = native.named('zonedSchedule');
      expect(calls, hasLength(seriesLength));
      expect(calls.first.arguments['scheduledDateTime'], '2026-12-02T09:00:00');
      expect(
        calls.any(
          (c) => (c.arguments as Map).containsKey('matchDateTimeComponents'),
        ),
        isFalse,
      );
    });

    test('a failure partway names the scheduled ids', () async {
      await init();
      native
        ..failing = 'zonedSchedule'
        ..failAfter = 3;

      final result = await every();

      expect(result.failureOrNull, isA<UnknownFailure>());
      expect(
        result.failureOrNull!.message,
        allOf(contains('[101, 102, 103]'), contains('native failure')),
      );
      expect(native.pending.keys, [101, 102, 103]);
    });

    test('rejects a base id whose range overflows 32 bits', () async {
      await init();

      final result = await at(
        () => notifications.scheduleEvery(
          0x7FFFFFFF,
          first: now,
          weeks: 2,
          title: 'T',
          body: 'B',
        ),
      );

      expect(result.failureOrNull, isA<ValidationFailure>());
      expect(native.named('zonedSchedule'), isEmpty);
    });
  });

  group('iOS pending limit', () {
    setUp(() => usePlatform(TargetPlatform.iOS));

    test('rejects a schedule that would pass 64 pending', () async {
      await init();
      native.pending.addAll({for (var i = 0; i < 60; i++) i: ''});

      final series = await at(
        () => notifications.scheduleEvery(
          100,
          first: DateTime.utc(2026, 11, 1, 8),
          weeks: 2,
          title: 'T',
          body: 'B',
        ),
      );
      native.pending.addAll({for (var i = 60; i < 64; i++) i: ''});
      final replacing = await at(
        () => notifications.scheduleIn(
          0,
          const Duration(minutes: 1),
          title: 'T',
          body: 'B',
        ),
      );
      final adding = await at(
        () => notifications.scheduleIn(
          64,
          const Duration(minutes: 1),
          title: 'T',
          body: 'B',
        ),
      );

      expect(series.failureOrNull, isA<ValidationFailure>());
      expect(replacing.isOk, isTrue);
      expect(adding.failureOrNull, isA<ValidationFailure>());
    });
  });

  group('countdown', () {
    setUp(
      () => notifications = LocalNotifications(
        channel: channel,
        countdownChannel: countdownChannel,
        androidIcon: 'ic_notification',
      ),
    );

    final endsAt = now.add(const Duration(seconds: 90));

    Future<Result<void>> showCountdown(DateTime endsAt) => at(
      () => notifications.showCountdown(
        2,
        endsAt: endsAt,
        title: 'Rest',
        body: 'Next: step 2',
        payload: 'timer',
      ),
    );

    test(
      'posts a silent ongoing chronometer that times out at the end',
      () async {
        await init();

        final result = await showCountdown(endsAt);

        expect(result.isOk, isTrue);
        final args = native.named('show').single.arguments as Map;
        expect(
          [args['id'], args['title'], args['body'], args['payload']],
          [2, 'Rest', 'Next: step 2', 'timer'],
        );
        final details = args['platformSpecifics'] as Map;
        expect(details['channelId'], 'timer');
        expect(details['channelName'], 'Timer');
        expect(details['importance'], Importance.defaultImportance.value);
        expect(details['playSound'], isFalse);
        expect(details['enableVibration'], isFalse);
        expect(details['silent'], isTrue);
        expect(details['onlyAlertOnce'], isTrue);
        expect(details['ongoing'], isTrue);
        expect(details['autoCancel'], isFalse);
        expect(details['requestPromotedOngoing'], isTrue);
        expect(details['when'], endsAt.millisecondsSinceEpoch);
        expect(details['usesChronometer'], isTrue);
        expect(details['chronometerCountDown'], isTrue);
        expect(details['timeoutAfter'], 90000);
      },
    );

    test('an end that is not in the future is a validation failure', () async {
      await init();

      final result = await showCountdown(now);

      expect(result.failureOrNull, isA<ValidationFailure>());
      expect(native.named('show'), isEmpty);
    });

    test('fails without a countdown channel', () async {
      notifications = LocalNotifications(
        channel: channel,
        androidIcon: 'ic_notification',
      );
      await init();

      final result = await showCountdown(endsAt);

      expect(result.failureOrNull, isA<UnknownFailure>());
      expect(native.named('show'), isEmpty);
    });

    test('fails on iOS without posting anything', () async {
      usePlatform(TargetPlatform.iOS);
      await init();

      final result = await showCountdown(endsAt);

      expect(result.failureOrNull, isA<UnknownFailure>());
      expect(native.named('show'), isEmpty);
    });
  });

  group('stopwatch', () {
    setUp(
      () => notifications = LocalNotifications(
        channel: channel,
        countdownChannel: countdownChannel,
        androidIcon: 'ic_notification',
      ),
    );

    final since = now.subtract(const Duration(minutes: 20));

    void expectStopwatch(Map<Object?, Object?> args) {
      expect(
        [args['id'], args['title'], args['body'], args['payload']],
        [3, 'Session', 'Step 1', 'open'],
      );
      final details = args['platformSpecifics'] as Map;
      expect(details['channelId'], 'timer');
      expect(details['silent'], isTrue);
      expect(details['onlyAlertOnce'], isTrue);
      expect(details['ongoing'], isTrue);
      expect(details['autoCancel'], isFalse);
      expect(details['requestPromotedOngoing'], isTrue);
      expect(details['when'], since.millisecondsSinceEpoch);
      expect(details['usesChronometer'], isTrue);
      expect(details['chronometerCountDown'], isFalse);
      expect(details['timeoutAfter'], isNull);
    }

    test('posts a silent ongoing chronometer counting up, kept', () async {
      await init();

      final result = await at(
        () => notifications.showStopwatch(
          3,
          since: since,
          title: 'Session',
          body: 'Step 1',
          payload: 'open',
        ),
      );

      expect(result.isOk, isTrue);
      expectStopwatch(native.named('show').single.arguments as Map);
    });

    Future<Result<void>> schedule(DateTime when) => at(
      () => notifications.scheduleStopwatch(
        3,
        when,
        since: since,
        title: 'Session',
        body: 'Step 1',
        payload: 'open',
      ),
    );

    test('is scheduled exactly, rounded up to a whole second', () async {
      await init();

      final result = await schedule(
        now.add(const Duration(seconds: 90, milliseconds: 200)),
      );

      expect(result.isOk, isTrue);
      final args = native.named('zonedSchedule').single.arguments as Map;
      expectStopwatch(args);
      expect(args['scheduledDateTime'], '2026-11-11T10:01:31');
      expect(args['platformSpecifics']['scheduleMode'], 'exactAllowWhileIdle');
      expect(native.named('show'), isEmpty);
    });

    test('falls back to an inexact alarm without the permission', () async {
      native.exactAllowed = false;
      await init();

      await schedule(now.add(const Duration(seconds: 90)));

      final args = native.named('zonedSchedule').single.arguments as Map;
      expect(
        args['platformSpecifics']['scheduleMode'],
        'inexactAllowWhileIdle',
      );
    });

    test('in the past is a validation failure', () async {
      await init();

      final result = await schedule(now.subtract(const Duration(seconds: 1)));

      expect(result.failureOrNull, isA<ValidationFailure>());
      expect(native.named('zonedSchedule'), isEmpty);
    });

    test('fails without a countdown channel or on iOS', () async {
      for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
        usePlatform(platform);
        notifications = LocalNotifications(
          channel: channel,
          countdownChannel: platform == TargetPlatform.iOS
              ? countdownChannel
              : null,
          androidIcon: 'ic_notification',
        );
        await init();

        final shown = await at(
          () => notifications.showStopwatch(3, since: since, title: 'Session'),
        );
        final scheduled = await schedule(now.add(const Duration(minutes: 1)));

        expect(shown.failureOrNull, isA<UnknownFailure>(), reason: '$platform');
        expect(scheduled.failureOrNull, isA<UnknownFailure>());
      }
      expect(native.named('show'), isEmpty);
      expect(native.named('zonedSchedule'), isEmpty);
    });
  });

  test('cancel, cancelEvery and cancelAll', () async {
    await init();

    await notifications.cancel(5);
    await notifications.cancelEvery(200);
    await notifications.cancelAll();

    expect(
      [for (final call in native.named('cancel')) call.arguments['id']],
      [5, for (var i = 200; i < 212; i++) i],
    );
    expect(native.named('cancelAll'), hasLength(1));
  });

  test('pending lists ids and payloads', () async {
    await init();
    native.pending.addAll({1: 'rest', 2: ''});

    final result = await notifications.pending();

    expect(result.valueOrNull, const [
      PendingNotification(1, 'rest'),
      PendingNotification(2, null),
    ]);
  });

  group('sync', () {
    OneOffNotification notice(
      int id, {
      int day = 13,
      String body = 'First',
      String? payload = 'reminder',
    }) => OneOffNotification(
      id,
      DateTime.utc(2026, 11, day, 7),
      title: 'Due today',
      body: body,
      payload: payload,
    );

    Future<Result<void>> sync(List<OneOffNotification> wanted) =>
        at(() => notifications.sync(100, count: 28, wanted: wanted));

    test(
      'schedules what is missing; taps and pending see the payload',
      () async {
        await init();

        final result = await sync([notice(105)]);

        expect(result.isOk, isTrue);
        final args = native.named('zonedSchedule').single.arguments as Map;
        expect(
          [args['id'], args['title'], args['body'], args['scheduledDateTime']],
          [105, 'Due today', 'First', '2026-11-13T08:00:00'],
        );
        expect(
          args['platformSpecifics']['scheduleMode'],
          'exactAllowWhileIdle',
        );
        expect(native.named('cancel'), isEmpty);
        expect((await notifications.pending()).valueOrNull, const [
          PendingNotification(105, 'reminder'),
        ]);
        await tap(native.pending[105]!);
        expect(taps, ['reminder']);
      },
    );

    test('a synced notification without payload reports none', () async {
      await init();

      await sync([notice(105, payload: null)]);
      await tap(native.pending[105]!);

      expect(taps, [null]);
      expect((await notifications.pending()).valueOrNull, const [
        PendingNotification(105, null),
      ]);
    });

    test('leaves an equal one alone and replaces a changed one', () async {
      await init();
      await sync([
        notice(105),
        notice(106, day: 15),
        notice(107),
        notice(108, payload: 'a'),
      ]);
      native.calls.clear();

      final result = await sync([
        notice(105),
        notice(106, day: 14),
        notice(107, body: 'Second'),
        notice(108, payload: 'b'),
      ]);

      expect(result.isOk, isTrue);
      // Earliest first.
      expect(scheduledIds(), [107, 108, 106]);
      expect([
        for (final call in native.named('cancel')) call.arguments['id'],
      ], unorderedEquals([106, 107, 108]));
    });

    test('cancels only the unwanted pending ones of its range', () async {
      await init();
      native.pending.addAll({99: '', 105: 'x', 127: '', 128: '', 1: ''});

      await sync(const []);

      expect(
        [for (final call in native.named('cancel')) call.arguments['id']],
        [105, 127],
      );
      expect(native.pending.keys, [99, 128, 1]);
    });

    test('tries every notification and returns the last failure', () async {
      await init();

      final result = await sync([notice(105, day: 10), notice(106)]);

      expect(result.failureOrNull, isA<ValidationFailure>());
      expect(scheduledIds(), [106]);
    });

    test('a failure to read the pending ones changes nothing', () async {
      await init();
      native.failing = 'pendingNotificationRequests';

      final result = await sync([notice(105)]);

      expect(result.failureOrNull, isA<UnknownFailure>());
      expect(native.named('zonedSchedule'), isEmpty);
    });

    test('rejects ids outside the range or given twice', () async {
      await init();

      final outside = await sync([notice(128)]);
      final twice = await sync([notice(105), notice(105, day: 14)]);

      expect(outside.failureOrNull, isA<ValidationFailure>());
      expect(twice.failureOrNull, isA<ValidationFailure>());
      expect(native.named('pendingNotificationRequests'), isEmpty);
    });

    test('a range that is empty or past 32 bits is refused', () async {
      await init();

      final empty = await notifications.sync(100, count: 0, wanted: const []);
      final overflowing = await notifications.sync(
        0x7FFFFFFF,
        count: 2,
        wanted: const [],
      );

      expect(empty.failureOrNull, isA<ValidationFailure>());
      expect(overflowing.failureOrNull, isA<ValidationFailure>());
      expect(native.named('pendingNotificationRequests'), isEmpty);
    });

    test('a notification now in the past cancels its pending one', () async {
      await init();
      native.pending[105] = 'outdated';

      final result = await sync([notice(105, day: 10)]);

      expect(result.failureOrNull, isA<ValidationFailure>());
      expect(native.pending, isEmpty);
      expect(native.named('zonedSchedule'), isEmpty);
    });

    test('a failing cancel lets the rest run and is returned', () async {
      await init();
      native
        ..pending[105] = 'x'
        ..failing = 'cancel';

      final result = await sync([notice(106)]);

      expect(result.failureOrNull, isA<UnknownFailure>());
      expect(scheduledIds(), [106]);
    });

    test('overlapping calls leave exactly the last wanted', () async {
      await init();

      final first = sync([notice(105), notice(106)]);
      final second = sync([notice(107)]);

      expect((await first).isOk, isTrue);
      expect((await second).isOk, isTrue);
      expect(native.pending.keys, [107]);
    });

    test('a granted exact-alarm permission reschedules', () async {
      await init();
      native.exactAllowed = false;
      await sync([notice(105)]);
      native
        ..exactAllowed = true
        ..calls.clear();

      await sync([notice(105)]);

      expect(
        native
            .named('zonedSchedule')
            .single
            .arguments['platformSpecifics']['scheduleMode'],
        'exactAllowWhileIdle',
      );
    });

    test('the same instant in another time zone is left alone', () async {
      await init();
      await sync([notice(105)]);
      deviceZone = 'America/New_York';
      await notifications.refreshTimeZone();
      native.calls.clear();

      final result = await sync([notice(105)]);

      expect(result.isOk, isTrue);
      expect(native.named('zonedSchedule'), isEmpty);
      expect(native.named('cancel'), isEmpty);
    });

    test('the launching tap arrives without the signature', () async {
      await init();
      await sync([notice(105)]);
      native.launch = launchedBy(native.pending[105]!);
      notifications = LocalNotifications(
        channel: channel,
        androidIcon: 'ic_notification',
      );

      await init();

      expect(taps, ['reminder']);
    });

    group('on iOS', () {
      setUp(() => usePlatform(TargetPlatform.iOS));

      // 28 daily reminders from 12 November, ids 100 to 127.
      List<OneOffNotification> month({int hour = 7}) => [
        for (var i = 0; i < 28; i++)
          OneOffNotification(
            100 + i,
            DateTime.utc(2026, 11, 12 + i, hour),
            title: 'T',
            body: 'B',
          ),
      ];

      test('replacing in-range ones never counts against the limit', () async {
        await init();
        native.pending.addAll({for (var i = 0; i < 36; i++) i: ''});
        await sync(month());
        native.calls.clear();

        final result = await sync(month(hour: 8));

        expect(result.isOk, isTrue);
        expect(scheduledIds(), hasLength(28));
        expect(native.pending, hasLength(iosPendingLimit));
      });

      test(
        'schedules the earliest that fit, cancelling outdated ones',
        () async {
          await init();
          native.pending.addAll({
            for (var i = 0; i < 40; i++) i: '',
            for (var id = 100; id < 128; id++) id: 'outdated',
          });

          final result = await sync(month());

          expect(result.failureOrNull, isA<ValidationFailure>());
          expect(scheduledIds(), [for (var id = 100; id < 124; id++) id]);
          expect(native.pending, hasLength(iosPendingLimit));
          expect(native.pending.values, isNot(contains('outdated')));
        },
      );
    });
  });

  group('openSettings', () {
    test('opens the settings on Android and iOS', () async {
      await init();
      final android = await notifications.openSettings();
      usePlatform(TargetPlatform.iOS);
      final ios = await notifications.openSettings();

      expect(android.isOk, isTrue);
      expect(ios.isOk, isTrue);
      expect(native.named('openAppNotificationSettings'), hasLength(2));
    });

    test('works when init failed', () async {
      native.failing = 'initialize';

      expect((await init()).isOk, isFalse);
      final result = await notifications.openSettings();

      expect(result.isOk, isTrue);
    });

    test('fails when they did not open', () async {
      await init();
      native.settingsOpen = false;

      final result = await notifications.openSettings();

      expect(result.failureOrNull, isA<UnknownFailure>());
    });
  });

  group('permissions on Android', () {
    test('status and request', () async {
      await init();
      native.enabled = false;

      expect(
        (await notifications.status()).valueOrNull,
        NotificationPermission.denied,
      );
      expect(
        (await notifications.request()).valueOrNull,
        NotificationPermission.granted,
      );
    });

    test('exact alarms', () async {
      await init();
      native.exactAllowed = false;

      expect((await notifications.canScheduleExact()).valueOrNull, isFalse);
      expect((await notifications.requestExact()).valueOrNull, isTrue);
      expect((await notifications.canScheduleExact()).valueOrNull, isTrue);
    });
  });

  group('permissions on iOS', () {
    setUp(() => usePlatform(TargetPlatform.iOS));

    test('status counts provisional as granted', () async {
      await init();

      native.iosPermissions = {'isProvisionalEnabled': true};
      expect(
        (await notifications.status()).valueOrNull,
        NotificationPermission.granted,
      );
      native.iosPermissions = {};
      expect(
        (await notifications.status()).valueOrNull,
        NotificationPermission.denied,
      );
    });

    test('request asks for alerts, badges and sounds', () async {
      await init();

      final result = await notifications.request();

      expect(result.valueOrNull, NotificationPermission.granted);
      final args = native.named('requestPermissions').single.arguments as Map;
      expect(
        [args['alert'], args['badge'], args['sound'], args['provisional']],
        [true, true, true, false],
      );
    });

    test('exact scheduling is always available', () async {
      await init();

      expect((await notifications.canScheduleExact()).valueOrNull, isTrue);
    });
  });

  group('platform errors', () {
    test('map to an unknown failure', () async {
      await init();
      native.failing = 'show';

      final result = await notifications.show(1, title: 'T', body: 'B');

      expect(result.failureOrNull, isA<UnknownFailure>());
    });

    test('a refused exact alarm maps to a permission failure', () async {
      await init();
      messenger.setMockMethodCallHandler(_pluginChannel, (call) async {
        if (call.method == 'zonedSchedule') {
          throw PlatformException(code: 'exact_alarms_not_permitted');
        }
        return native.handle(call);
      });

      final result = await at(
        () => notifications.scheduleIn(
          1,
          const Duration(minutes: 1),
          title: 'T',
          body: 'B',
        ),
      );

      expect(result.failureOrNull, isA<PermissionFailure>());
    });
  });
}
