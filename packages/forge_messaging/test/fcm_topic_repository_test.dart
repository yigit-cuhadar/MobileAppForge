import 'dart:async';
import 'dart:math';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forge_core/forge_core.dart';
import 'package:forge_messaging/forge_messaging.dart';
import 'package:forge_messaging/src/data/fcm_topic_repository.dart';
import 'package:forge_notifications/forge_notifications.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

class _MockMessaging extends Mock implements FirebaseMessaging {}

class _MockNotifications extends Mock implements Notifications {}

const _channel = NotificationChannel(
  id: 'news',
  name: 'News',
  description: 'What is new',
  importance: Importance.defaultImportance,
);

const _topics = LanguageTopics(
  'news',
  languages: ['en', 'de'],
  segments: ['free', 'paid'],
);

void main() {
  late _MockMessaging messaging;
  late _MockNotifications notifications;
  late StreamController<RemoteMessage> messages;
  late StreamController<RemoteMessage> opened;
  late NotificationTaps taps;
  late List<String?> tapped;
  late FcmTopicRepository repository;

  /// As a launch builds it: what it followed before is only on the device.
  FcmTopicRepository build() => FcmTopicRepository(
    messaging,
    _topics,
    notificationId: 7,
    channel: _channel,
    tapPayload: 'news',
    onMessage: messages.stream,
    onMessageOpenedApp: opened.stream,
    notifications: Future.value(notifications),
    taps: taps,
    preferences: SharedPreferencesAsync(),
  );

  List<String> left() =>
      verify(() => messaging.unsubscribeFromTopic(captureAny())).captured
          .cast<String>();

  setUp(() {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    messaging = _MockMessaging();
    notifications = _MockNotifications();
    messages = StreamController.broadcast();
    opened = StreamController.broadcast();
    taps = NotificationTaps();
    tapped = [];
    taps.stream.listen(tapped.add);
    when(() => messaging.getInitialMessage()).thenAnswer((_) async => null);
    when(() => messaging.getAPNSToken()).thenAnswer((_) async => null);
    when(() => messaging.setAutoInitEnabled(any())).thenAnswer((_) async {});
    when(() => messaging.subscribeToTopic(any())).thenAnswer((_) async {});
    when(() => messaging.unsubscribeFromTopic(any())).thenAnswer((_) async {});
    when(
      () => notifications.show(
        any(),
        title: any(named: 'title'),
        body: any(named: 'body'),
        payload: any(named: 'payload'),
        channel: any(named: 'channel'),
      ),
    ).thenAnswer((_) async => const Ok(null));
    repository = build();
  });

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    unawaited(messages.close());
    unawaited(opened.close());
  });

  test('names a language topic and its segments', () {
    expect(_topics.topic('en'), 'news_en');
    expect(_topics.topic('en', segment: 'paid'), 'news_en_paid');
  });

  test('follows its language and leaves the others', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;

    final result = await repository.follow('en');

    expect(result.valueOrNull, isTrue);
    verifyInOrder([
      () => messaging.subscribeToTopic('news_en'),
      () => messaging.unsubscribeFromTopic('news_de'),
      () => messaging.unsubscribeFromTopic('news_de_free'),
      () => messaging.unsubscribeFromTopic('news_de_paid'),
    ]);
    verifyNever(() => messaging.unsubscribeFromTopic('news_en'));
  });

  test('without a segment it keeps the segment topics', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;

    await repository.follow('en');

    for (final topic in const ['news_en_free', 'news_en_paid']) {
      verifyNever(() => messaging.subscribeToTopic(topic));
      verifyNever(() => messaging.unsubscribeFromTopic(topic));
    }
  });

  test('follows its segment and leaves the others', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;

    expect((await repository.follow('en', segment: 'paid')).valueOrNull, true);
    verifyInOrder([
      () => messaging.subscribeToTopic('news_en'),
      () => messaging.subscribeToTopic('news_en_paid'),
      () => messaging.unsubscribeFromTopic('news_en_free'),
    ]);

    await repository.follow('en', segment: 'free');
    verifyInOrder([
      () => messaging.subscribeToTopic('news_en_free'),
      () => messaging.unsubscribeFromTopic('news_en_paid'),
    ]);
  });

  test('once every topic was swept, it leaves only those it followed, '
      'across launches', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    await repository.follow('en', segment: 'free');
    expect(left(), hasLength(4));

    await build().follow('en');
    await build().follow('en', segment: 'free');
    verifyNever(() => messaging.unsubscribeFromTopic(any()));

    await build().follow('en', segment: 'paid');
    expect(left(), ['news_en_free']);
    await build().follow('de', segment: 'paid');
    expect(left(), ['news_en', 'news_en_paid']);
  });

  test('a topic it could not leave is a failure that keeps no other step '
      'back, and is left by the next follow', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    when(() => messaging.unsubscribeFromTopic('news_de'))
        .thenThrow(Exception('offline'));

    expect((await repository.follow('en', segment: 'paid')).isOk, isFalse);
    verify(() => messaging.subscribeToTopic('news_en')).called(1);
    verify(() => messaging.subscribeToTopic('news_en_paid')).called(1);
    expect(left(), ['news_en_free', 'news_de', 'news_de_free', 'news_de_paid']);

    when(() => messaging.unsubscribeFromTopic('news_de'))
        .thenAnswer((_) async {});
    expect((await build().follow('en', segment: 'paid')).valueOrNull, isTrue);
    expect(left(), ['news_de']);
  });

  test('a failed subscription leaves nothing, and the next follow does all '
      'of it', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    await repository.follow('en');
    left();
    when(() => messaging.subscribeToTopic('news_de'))
        .thenThrow(Exception('offline'));

    expect((await repository.follow('de')).isOk, isFalse);
    verifyNever(() => messaging.unsubscribeFromTopic(any()));

    // Perhaps subscribed all the same: the language after it leaves both.
    await build().follow('en');
    expect(left(), ['news_de']);
  });

  test('turns on push tokens before following', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;

    await repository.follow('en');

    verifyInOrder([
      () => messaging.setAutoInitEnabled(true),
      () => messaging.subscribeToTopic('news_en'),
    ]);
  });

  test('on iOS without an APNs token it follows nothing and says so', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;

    final result = await repository.follow('en');

    expect(result.valueOrNull, isFalse);
    verify(() => messaging.setAutoInitEnabled(true)).called(1);
    verifyNever(() => messaging.subscribeToTopic(any()));
  });

  test('on iOS with an APNs token it follows', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    when(() => messaging.getAPNSToken()).thenAnswer((_) async => 'apns');

    expect((await repository.follow('en')).valueOrNull, isTrue);

    verify(() => messaging.subscribeToTopic('news_en')).called(1);
  });

  test('a failed subscription is a failure', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    when(() => messaging.subscribeToTopic(any()))
        .thenThrow(Exception('no Play services'));

    expect((await repository.follow('en')).isOk, isFalse);
  });

  test('follows called at once take their turns: the last one stands, on the '
      'device too', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    for (var seed = 0; seed < 50; seed++) {
      SharedPreferencesAsyncPlatform.instance =
          InMemorySharedPreferencesAsync.empty();
      final random = Random(seed);
      final subscribed = <String>{};
      Future<void> answer(void Function() change) async {
        for (var wait = random.nextInt(8); wait > 0; wait--) {
          await Future<void>.value();
        }
        change();
      }

      when(() => messaging.subscribeToTopic(any())).thenAnswer((call) {
        final topic = call.positionalArguments.single as String;
        return answer(() => subscribed.add(topic));
      });
      when(() => messaging.unsubscribeFromTopic(any())).thenAnswer((call) {
        final topic = call.positionalArguments.single as String;
        return answer(() => subscribed.remove(topic));
      });
      final repository = build();
      await repository.follow('en', segment: 'free');

      await Future.wait([
        repository.follow('en', segment: 'paid'),
        repository.follow('de', segment: 'free'),
        repository.follow('de', segment: 'paid'),
      ]);
      expect(subscribed, {'news_de', 'news_de_paid'}, reason: 'seed $seed');

      await build().follow('en', segment: 'free');
      expect(subscribed, {'news_en', 'news_en_free'}, reason: 'seed $seed');
    }
  });

  test('a failed follow does not hold up the ones waiting for it', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    when(() => messaging.subscribeToTopic('news_en'))
        .thenThrow(Exception('offline'));

    final results = await Future.wait([
      repository.follow('en'),
      repository.follow('de'),
    ]);

    expect(results.map((result) => result.isOk), [false, true]);
  });

  test('shows a message arriving in front of the app', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    await repository.follow('en');

    messages
      ..add(
        const RemoteMessage(
          notification: RemoteNotification(title: 'New', body: 'Items'),
        ),
      )
      ..add(const RemoteMessage(data: {'silent': 'yes'}));
    await pumpEventQueue();

    verify(
      () => notifications.show(
        7,
        title: 'New',
        body: 'Items',
        payload: 'news',
        channel: _channel,
      ),
    ).called(1);
  });

  test('shows nothing before the first follow', () async {
    messages.add(
      const RemoteMessage(notification: RemoteNotification(title: 'New')),
    );
    await pumpEventQueue();

    verifyNever(
      () => notifications.show(
        any(),
        title: any(named: 'title'),
        body: any(named: 'body'),
        payload: any(named: 'payload'),
        channel: any(named: 'channel'),
      ),
    );
  });

  test('reports taps, including the one that launched the app', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    when(() => messaging.getInitialMessage())
        .thenAnswer((_) async => const RemoteMessage());

    await repository.follow('en');
    opened.add(const RemoteMessage());
    await pumpEventQueue();

    expect(tapped, ['news', 'news']);
  });

  test('a message with a link reports the link instead', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    when(
      () => messaging.getInitialMessage(),
    ).thenAnswer((_) async => const RemoteMessage(data: {'link': '/programs'}));

    await repository.follow('en');
    opened
      ..add(const RemoteMessage(data: {'link': '/progress'}))
      ..add(const RemoteMessage(data: {'link': ''}));
    await pumpEventQueue();

    expect(tapped, ['/programs', '/progress', 'news']);
  });

  test('shown in front, it carries the link as its payload', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    await repository.follow('en');

    messages.add(
      const RemoteMessage(
        notification: RemoteNotification(title: 'New', body: 'Items'),
        data: {'link': '/programs'},
      ),
    );
    await pumpEventQueue();

    verify(
      () => notifications.show(
        7,
        title: 'New',
        body: 'Items',
        payload: '/programs',
        channel: _channel,
      ),
    ).called(1);
  });

  test('listens once however often it follows', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;

    await repository.follow('en');
    await repository.follow('de');

    verify(() => messaging.getInitialMessage()).called(1);
  });
}
