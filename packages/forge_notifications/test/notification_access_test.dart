import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:forge_core/forge_core.dart';
import 'package:forge_notifications/forge_notifications.dart';
import 'package:mocktail/mocktail.dart';

class MockNotifications extends Mock implements Notifications {}

void main() {
  late MockNotifications notifications;
  late Directory directory;
  late DeviceNotificationAccess access;

  setUp(() {
    notifications = MockNotifications();
    directory = Directory.systemTemp.createTempSync('notifications');
    access = DeviceNotificationAccess(
      Future.value(notifications),
      NotificationsAskedMarker(() async => directory),
    );
  });

  tearDown(() => directory.deleteSync(recursive: true));

  test('a request is remembered as asked on the device', () async {
    when(notifications.request)
        .thenAnswer((_) async => const Ok(NotificationPermission.denied));
    expect((await access.askedHere()).valueOrNull, isFalse);

    expect((await access.request()).valueOrNull, isFalse);

    expect((await access.askedHere()).valueOrNull, isTrue);
    expect(File('${directory.path}/notifications_asked').existsSync(), isTrue);
  });

  test('a failed request is not remembered as asked', () async {
    when(notifications.request)
        .thenAnswer((_) async => const Err(UnknownFailure('no')));

    expect((await access.request()).isOk, isFalse);

    expect((await access.askedHere()).valueOrNull, isFalse);
  });

  test('access is whether the device grants it', () async {
    when(notifications.status)
        .thenAnswer((_) async => const Ok(NotificationPermission.denied));
    when(notifications.request)
        .thenAnswer((_) async => const Ok(NotificationPermission.granted));

    expect((await access.allowed()).valueOrNull, isFalse);
    expect((await access.request()).valueOrNull, isTrue);
  });

  test('settings that do not open are a failure', () async {
    when(notifications.openSettings)
        .thenAnswer((_) async => const Err(UnknownFailure('no')));

    expect((await access.openSettings()).isOk, isFalse);
  });

  test('the marker is made in a directory that does not exist yet', () async {
    final marker = NotificationsAskedMarker(
      () async => Directory('${directory.path}/support'),
    );

    expect((await marker.exists()).valueOrNull, isFalse);
    expect((await marker.set()).isOk, isTrue);
    expect((await marker.exists()).valueOrNull, isTrue);
  });
}
