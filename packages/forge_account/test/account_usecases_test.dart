import 'package:flutter_test/flutter_test.dart';
import 'package:forge_account/forge_account.dart';
import 'package:forge_core/forge_core.dart';
import 'package:mocktail/mocktail.dart';

class MockAccountRepository extends Mock implements AccountRepository {}

class MockLocalAccountData extends Mock implements LocalAccountData {}

class MockTelemetry extends Mock implements Telemetry {}

class MockAccountEvents extends Mock implements AccountEvents {}

void main() {
  late MockAccountRepository account;
  late MockLocalAccountData local;
  late MockTelemetry telemetry;
  late MockAccountEvents events;

  setUp(() {
    account = MockAccountRepository();
    local = MockLocalAccountData();
    telemetry = MockTelemetry();
    events = MockAccountEvents();
    when(() => account.deleteAccount(appleCode: any(named: 'appleCode')))
        .thenAnswer((_) async => const Ok(null));
    when(() => local.clear(any())).thenAnswer((_) async => const Ok(null));
    when(() => local.holdWrites(any())).thenAnswer((_) async {});
    when(() => local.releaseWrites(any())).thenAnswer((_) async {});
    when(() => telemetry.forget(any())).thenAnswer((_) async => const Ok(null));
    when(() => events.accountDelete()).thenAnswer((_) async {});
  });

  group('DeleteUserAccount', () {
    DeleteUserAccount delete() =>
        DeleteUserAccount(account, local, telemetry, events);

    setUp(
      () =>
          when(() => account.signOut()).thenAnswer((_) async => const Ok(null)),
    );

    test('clears the device while still signed in, then signs out', () async {
      expect((await delete()((uid: 'u1', appleCode: null))).isOk, isTrue);
      verifyInOrder([
        () => local.holdWrites('u1'),
        () => account.deleteAccount(),
        () => local.clear('u1'),
        () => telemetry.forget('u1'),
        () => account.signOut(),
      ]);
    });

    test('logs the deletion before collection for the user stops', () async {
      await delete()((uid: 'u1', appleCode: null));
      verifyInOrder([
        () => account.deleteAccount(),
        () => events.accountDelete(),
        () => telemetry.forget('u1'),
      ]);
    });

    test('passes the Apple code on to the server', () async {
      await delete()((uid: 'u1', appleCode: 'code-1'));
      verify(() => account.deleteAccount(appleCode: 'code-1')).called(1);
    });

    test('a server failure keeps everything and stays signed in', () async {
      when(() => account.deleteAccount())
          .thenAnswer((_) async => const Err(NetworkFailure()));
      expect(
        (await delete()((uid: 'u1', appleCode: null))).failureOrNull,
        isA<NetworkFailure>(),
      );
      verifyNever(() => local.clear(any()));
      verifyNever(() => telemetry.forget(any()));
      verifyNever(() => events.accountDelete());
      verifyNever(() => account.signOut());
      verifyInOrder([
        () => local.holdWrites('u1'),
        () => account.deleteAccount(),
        () => local.releaseWrites('u1'),
      ]);
    });

    test('data gone but the sign-in left: the device is cleared, the user '
        'stays signed in to finish', () async {
      when(() => account.deleteAccount())
          .thenAnswer((_) async => const Err(PartlyDeletedFailure()));
      expect(
        (await delete()((uid: 'u1', appleCode: null))).failureOrNull,
        isA<PartlyDeletedFailure>(),
      );
      verify(() => local.clear('u1')).called(1);
      verify(() => telemetry.forget('u1')).called(1);
      verifyNever(() => account.signOut());
      verifyNever(() => local.releaseWrites(any()));
    });

    test(
      'once data is gone, a failed retry never gives the writes back',
      () async {
        final answers = <Result<void>>[
          const Err(PartlyDeletedFailure()),
          const Err(NetworkFailure()),
          const Err(AuthFailure('old', code: recentLoginRequiredCode)),
          const Ok(null),
        ];
        when(() => account.deleteAccount())
            .thenAnswer((_) async => answers.removeAt(0));
        final deletion = delete();
        Future<Failure?> attempt() async =>
            (await deletion((uid: 'u1', appleCode: null))).failureOrNull;
        expect(await attempt(), isA<PartlyDeletedFailure>());
        expect(await attempt(), isA<PartlyDeletedFailure>());
        expect(
          await attempt(),
          isA<AuthFailure>().having(
            (f) => f.code,
            'code',
            recentLoginRequiredCode,
          ),
        );
        verifyNever(() => account.signOut());
        expect(await attempt(), isNull);
        verify(() => account.signOut()).called(1);
        verifyNever(() => local.releaseWrites(any()));
      },
    );

    test('a local leftover does not undo a done deletion', () async {
      when(() => local.clear(any()))
          .thenAnswer((_) async => const Err(UnknownFailure()));
      when(() => telemetry.forget(any()))
          .thenAnswer((_) async => const Err(UnknownFailure()));
      expect((await delete()((uid: 'u1', appleCode: null))).isOk, isTrue);
      verify(() => account.signOut()).called(1);
    });
  });
}
