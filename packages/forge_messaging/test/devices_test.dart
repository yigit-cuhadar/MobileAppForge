import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_async/fake_async.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forge_auth/forge_auth.dart';
import 'package:forge_core/forge_core.dart';
import 'package:forge_device/forge_device.dart';
import 'package:forge_messaging/forge_messaging.dart';
import 'package:forge_messaging/src/data/firestore_device_repository.dart';
import 'package:mocktail/mocktail.dart';

class MockRepository extends Mock implements DeviceRepository {}

class MockAuthRepository extends Mock implements AuthRepository {}

class _Tokens implements PushTokenSource {
  String? token;
  final changed = StreamController<void>.broadcast(sync: true);

  @override
  Future<String?> read() async => token;

  @override
  Stream<void> changes() => changed.stream;
}

class _Details implements DeviceDetailsSource {
  _Details(this.details);

  DeviceDetails details;

  @override
  Future<DeviceDetails> read() async => details;
}

const _iphone = Device(
  installId: '0123456789abcdef0123456789abcdef',
  model: 'iPhone15,2',
  platform: 'ios',
  osVersion: '18.1',
  appVersion: '1.0.0+12',
);

void main() {
  setUpAll(() {
    registerFallbackValue(_iphone);
    registerFallbackValue(DateTime(2026));
  });

  group('RecordDevice', () {
    late MockRepository repository;
    final now = DateTime(2026, 11, 21, 12);

    RecordDevice record() =>
        RecordDevice(repository, () => now, paused: () => false);

    void lastRecord(DeviceRecord? record) =>
        when(() => repository.lastRecord()).thenAnswer((_) async => Ok(record));

    setUp(() {
      repository = MockRepository();
      when(() => repository.current())
          .thenAnswer((_) async => const Ok(_iphone));
      when(() => repository.record(any(), any(), any()))
          .thenAnswer((_) async => const Ok(null));
    });

    test('writes on this install\'s first run', () async {
      lastRecord(null);
      expect((await record()('u1')).valueOrNull, isTrue);
      verify(() => repository.record('u1', _iphone, now)).called(1);
    });

    test('skips the same user and device within a day', () async {
      lastRecord(
        DeviceRecord(
          uid: 'u1',
          device: _iphone,
          at: now.subtract(const Duration(hours: 23)),
        ),
      );
      expect((await record()('u1')).valueOrNull, isFalse);
      verifyNever(() => repository.record(any(), any(), any()));
    });

    test('writes after a day, for another user or a changed device', () async {
      final cases = [
        DeviceRecord(
          uid: 'u1',
          device: _iphone,
          at: now.subtract(RecordDevice.refreshAfter),
        ),
        DeviceRecord(uid: 'u2', device: _iphone, at: now),
        DeviceRecord(
          uid: 'u1',
          device: const Device(
            installId: '0123456789abcdef0123456789abcdef',
            model: 'iPhone15,2',
            platform: 'ios',
            osVersion: '18.0',
            appVersion: '1.0.0+12',
          ),
          at: now,
        ),
      ];
      for (final last in cases) {
        lastRecord(last);
        expect((await record()('u1')).valueOrNull, isTrue, reason: '$last');
      }
      verify(() => repository.record('u1', _iphone, now)).called(3);
    });

    test('writes when the last record cannot be read', () async {
      when(() => repository.lastRecord())
          .thenAnswer((_) async => const Err(UnknownFailure()));
      expect((await record()('u1')).valueOrNull, isTrue);
    });

    test('records nothing on another platform', () async {
      when(() => repository.current()).thenAnswer(
        (_) async => const Ok(
          Device(
            installId: '0123456789abcdef0123456789abcdef',
            model: '',
            platform: 'macos',
            osVersion: '',
            appVersion: '',
          ),
        ),
      );
      expect((await record()('u1')).valueOrNull, isFalse);
      verifyNever(() => repository.lastRecord());
    });

    test('passes on a failed write', () async {
      lastRecord(null);
      when(() => repository.record(any(), any(), any()))
          .thenAnswer((_) async => const Err(NetworkFailure()));
      expect((await record()('u1')).failureOrNull, isA<NetworkFailure>());
    });
  });

  group('FirestoreDeviceRepository', () {
    late Directory directory;
    late FakeFirebaseFirestore firestore;
    late _Details details;
    late _Tokens tokens;

    FirestoreDeviceRepository repository() => FirestoreDeviceRepository(
      firestore,
      details,
      () async => directory,
      tokens,
      devices: (uid) => 'users/$uid/devices',
      random: Random(1),
    );

    setUp(() async {
      directory = await Directory.systemTemp.createTemp('devices');
      firestore = FakeFirebaseFirestore();
      tokens = _Tokens();
      details = _Details(
        DeviceDetails(
          appVersion: '1.0.0+12',
          platform: 'ios',
          osVersion: '18.1',
          deviceModel: 'x' * 150,
          locale: 'en-GB',
        ),
      );
    });

    tearDown(() => directory.delete(recursive: true));

    test('keeps one install id, made once, across instances', () async {
      final first = (await repository().current()).valueOrNull!;
      expect(first.installId, matches(RegExp(r'^[0-9a-f]{32}$')));
      final again = (await FirestoreDeviceRepository(
        firestore,
        details,
        () async => directory,
        tokens,
        devices: (uid) => 'users/$uid/devices',
        random: Random(2),
      ).current()).valueOrNull!;
      expect(again.installId, first.installId);
      expect(first.platform, 'ios');
      expect(
        first.model.length,
        FirestoreDeviceRepository.maxLength,
        reason: 'cut to what the rules allow',
      );
    });

    test('writes the device document and remembers the record', () async {
      final repo = repository();
      final device = (await repo.current()).valueOrNull!;
      expect((await repo.lastRecord()).valueOrNull, isNull);
      final at = DateTime(2026, 11, 21, 12);

      expect((await repo.record('u1', device, at)).isOk, isTrue);

      final doc = await firestore
          .doc('users/u1/devices/${device.installId}')
          .get();
      expect(doc.data(), {
        'model': device.model,
        'platform': 'ios',
        'osVersion': '18.1',
        'appVersion': '1.0.0+12',
        'lastSeenAt': isA<Timestamp>(),
      });
      expect(
        (await repo.lastRecord()).valueOrNull,
        DeviceRecord(uid: 'u1', device: device, at: at),
      );
    });

    test('writes and remembers the push token once there is one', () async {
      tokens.token = 'fcm-token';
      final repo = repository();
      final device = (await repo.current()).valueOrNull!;
      expect(device.pushToken, 'fcm-token');
      final at = DateTime(2026, 11, 24, 9);

      await repo.record('u1', device, at);

      final doc = await firestore
          .doc('users/u1/devices/${device.installId}')
          .get();
      expect(doc.data()!['pushToken'], 'fcm-token');
      expect(
        (await repo.lastRecord()).valueOrNull,
        DeviceRecord(uid: 'u1', device: device, at: at),
      );
    });

    test('drops a token the rules would refuse', () async {
      for (final token in [
        '',
        'x' * (FirestoreDeviceRepository.maxTokenLength + 1),
      ]) {
        tokens.token = token;
        expect((await repository().current()).valueOrNull!.pushToken, isNull);
      }
    });

    test('passes on token changes', () async {
      final changes = <void>[];
      repository().pushTokenChanges().listen(changes.add);
      tokens.changed.add(null);
      await pumpEventQueue();
      expect(changes, hasLength(1));
    });
  });

  group('DeviceSession', () {
    late MockRepository repository;
    late StreamController<AuthUser?> users;
    late StreamController<void> tokenChanges;
    late ValueNotifier<bool> paused;
    AuthUser? current;

    void signIn(AuthUser? user) => users.add(current = user);

    setUp(() {
      current = null;
      paused = ValueNotifier(false);
      repository = MockRepository();
      users = StreamController.broadcast(sync: true);
      tokenChanges = StreamController.broadcast(sync: true);
      final auth = MockAuthRepository();
      when(auth.watchUser).thenAnswer((_) => users.stream);
      when(() => auth.currentUser).thenAnswer((_) => current);
      when(repository.pushTokenChanges).thenAnswer((_) => tokenChanges.stream);
      when(repository.current).thenAnswer((_) async => const Ok(_iphone));
      when(repository.lastRecord).thenAnswer((_) async => const Ok(null));
      when(() => repository.record(any(), any(), any()))
          .thenAnswer((_) async => const Ok(null));
      addTearDown(
        DeviceSession(
          watchAuthUser: WatchAuthUser(auth),
          recordDevice: RecordDevice(
            repository,
            DateTime.now,
            paused: () => paused.value,
          ),
          watchPushTokenChanges: WatchPushTokenChanges(repository),
          getCurrentUser: GetCurrentUser(auth),
          paused: paused,
        ).cancel,
      );
    });

    test('records for each user and again on a new push token', () async {
      tokenChanges.add(null);
      await pumpEventQueue();
      verifyNever(() => repository.record(any(), any(), any()));

      signIn(const AuthUser(id: 'u1'));
      await pumpEventQueue();
      tokenChanges.add(null);
      await pumpEventQueue();
      verify(() => repository.record('u1', _iphone, any())).called(2);

      signIn(null);
      await pumpEventQueue();
      tokenChanges.add(null);
      await pumpEventQueue();
      verifyNever(() => repository.record(any(), any(), any()));
    });

    test('paused, it records nothing, and what came meanwhile after', () async {
      signIn(const AuthUser(id: 'u1'));
      await pumpEventQueue();
      clearInteractions(repository);

      paused.value = true;
      tokenChanges.add(null);
      await pumpEventQueue();
      verifyNever(() => repository.record(any(), any(), any()));

      paused.value = false;
      await pumpEventQueue();
      verify(() => repository.record('u1', _iphone, any())).called(1);
    });

    test(
      'a pause that begins while the push token is read stops the write',
      () async {
        final token = Completer<Result<Device>>();
        when(repository.current).thenAnswer((_) => token.future);
        signIn(const AuthUser(id: 'u1'));
        await pumpEventQueue();

        paused.value = true;
        token.complete(const Ok(_iphone));
        await pumpEventQueue();
        verifyNever(() => repository.record(any(), any(), any()));
      },
    );

    test(
      'a user deleted in the pause is not recorded, the next one is',
      () async {
        signIn(const AuthUser(id: 'u1'));
        await pumpEventQueue();
        clearInteractions(repository);

        paused.value = true;
        // Firebase's current user goes before the stream tells of it.
        current = null;
        paused.value = false;
        tokenChanges.add(null);
        await pumpEventQueue();
        verifyNever(() => repository.record(any(), any(), any()));

        paused.value = true;
        signIn(const AuthUser(id: 'guest'));
        await pumpEventQueue();
        paused.value = false;
        await pumpEventQueue();
        verify(() => repository.record('guest', _iphone, any())).called(1);
        verifyNever(() => repository.record('u1', any(), any()));
      },
    );
  });

  group('ForgetPushToken', () {
    late MockRepository repository;
    final now = DateTime(2026, 11, 24, 12);
    const withToken = Device(
      installId: '0123456789abcdef0123456789abcdef',
      model: 'iPhone15,2',
      platform: 'ios',
      osVersion: '18.1',
      appVersion: '1.0.0+12',
      pushToken: 'fcm-token',
    );

    ForgetPushToken forget() => ForgetPushToken(repository, () => now);

    setUp(() {
      repository = MockRepository();
      when(repository.current).thenAnswer((_) async => const Ok(withToken));
      when(() => repository.record(any(), any(), any()))
          .thenAnswer((_) async => const Ok(null));
    });

    test('rewrites the record without the token', () async {
      when(repository.lastRecord).thenAnswer(
        (_) async => Ok(DeviceRecord(uid: 'u1', device: withToken, at: now)),
      );
      expect((await forget()('u1')).isOk, isTrue);
      verify(() => repository.record('u1', _iphone, now)).called(1);
    });

    test('writes nothing when the last record has no token', () async {
      when(repository.lastRecord).thenAnswer(
        (_) async => Ok(DeviceRecord(uid: 'u1', device: _iphone, at: now)),
      );
      expect((await forget()('u1')).isOk, isTrue);
      verifyNever(() => repository.record(any(), any(), any()));
    });

    test('gives up offline instead of holding the sign-out', () {
      fakeAsync((async) {
        when(repository.lastRecord).thenAnswer((_) async => const Ok(null));
        when(() => repository.record(any(), any(), any()))
            .thenAnswer((_) => Completer<Result<void>>().future);
        Result<void>? result;
        unawaited(forget()('u1').then((value) => result = value));
        async.elapse(ForgetPushToken.limit);
        expect(result?.failureOrNull, isA<NetworkFailure>());
      });
    });
  });

  group('SignOutForgettingPushToken', () {
    late MockAuthRepository auth;
    late List<String> calls;

    setUp(() {
      auth = MockAuthRepository();
      calls = [];
      when(auth.signOut).thenAnswer((_) async {
        calls.add('signOut');
        return const Ok(null);
      });
    });

    SignOutForgettingPushToken signOut({required bool forgets}) {
      final repository = MockRepository();
      when(repository.lastRecord).thenAnswer((_) async {
        calls.add('forget');
        return const Ok(null);
      });
      when(repository.current).thenAnswer(
        (_) async => forgets ? const Ok(_iphone) : const Err(UnknownFailure()),
      );
      when(() => repository.record(any(), any(), any()))
          .thenAnswer((_) async => const Ok(null));
      return SignOutForgettingPushToken(
        auth,
        GetCurrentUser(auth),
        ForgetPushToken(repository, DateTime.now),
      );
    }

    test('clears the token first, then signs out', () async {
      when(() => auth.currentUser).thenReturn(const AuthUser(id: 'u1'));
      expect((await signOut(forgets: true)()).isOk, isTrue);
      expect(calls, ['forget', 'signOut']);
    });

    test('signs out even when clearing failed or nobody is in', () async {
      when(() => auth.currentUser).thenReturn(const AuthUser(id: 'u1'));
      expect((await signOut(forgets: false)()).isOk, isTrue);
      expect(calls, ['forget', 'signOut']);

      calls.clear();
      when(() => auth.currentUser).thenReturn(null);
      expect((await signOut(forgets: true)()).isOk, isTrue);
      expect(calls, ['signOut']);
    });
  });
}
