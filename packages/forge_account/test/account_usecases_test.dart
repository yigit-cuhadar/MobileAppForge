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
  late DeletionUnderway memory;

  setUp(() {
    memory = DeletionUnderway();
    account = MockAccountRepository();
    local = MockLocalAccountData();
    telemetry = MockTelemetry();
    events = MockAccountEvents();
    when(() => account.reachServer(any()))
        .thenAnswer((_) async => const Ok(null));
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
        DeleteUserAccount(account, local, telemetry, events, memory);

    setUp(
      () =>
          when(() => account.signOut()).thenAnswer((_) async => const Ok(null)),
    );

    test('clears the device while still signed in, then signs out', () async {
      expect((await delete()((uid: 'u1', appleCode: null))).isOk, isTrue);
      verifyInOrder([
        () => local.holdWrites('u1'),
        () => account.reachServer('u1'),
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
        // Nor clears again a device that was cleared.
        verify(() => local.clear('u1')).called(1);
        verify(() => events.accountDelete()).called(1);
        expect(await attempt(), isNull);
        verify(() => account.signOut()).called(1);
        verifyNever(() => local.releaseWrites(any()));
      },
    );

    group('while nobody can tell what the server did', () {
      late List<Result<void>> answers;
      late DeleteUserAccount deletion;

      Future<Failure?> attempt([String? code]) async =>
          (await deletion((uid: 'u1', appleCode: code))).failureOrNull;

      setUp(() {
        deletion = delete();
        when(() => account.deleteAccount(appleCode: any(named: 'appleCode')))
            .thenAnswer((_) async => answers.removeAt(0));
      });

      test('the writes stay held and nothing is cleared, whatever refuses '
          'the next attempts', () async {
        answers = const [
          Err(DeletionUnknownFailure()),
          Err(NetworkFailure()),
          Err(DeletionUnavailableFailure()),
          Err(AppleNotRevokedFailure()),
          Err(AuthFailure('old', code: recentLoginRequiredCode)),
        ].toList();
        for (var i = 0; i < 4; i++) {
          expect(await attempt('code-1'), isA<DeletionUnknownFailure>());
        }
        expect(await attempt(), isA<AuthFailure>());
        verifyNever(() => local.releaseWrites(any()));
        verifyNever(() => local.clear(any()));
        verifyNever(() => telemetry.forget(any()));
        verifyNever(() => events.accountDelete());
        verifyNever(() => account.signOut());
      });

      test('an attempt that gets its answer finishes', () async {
        answers = const <Result<void>>[
          Err(DeletionUnknownFailure()),
          Ok(null),
        ].toList();
        expect(await attempt(), isA<DeletionUnknownFailure>());
        expect(await attempt(), isNull);
        verifyInOrder([
          () => local.clear('u1'),
          () => telemetry.forget('u1'),
          () => account.signOut(),
        ]);
        verifyNever(() => local.releaseWrites(any()));
      });

      test(
        'the lost call\'s Apple code refused as used asks for a new one, '
        'and is kept, as the server takes it once the user is gone',
        () async {
          const used = Err<void>(AppleNotRevokedFailure('used', null, true));
          answers = [
            const Err(DeletionUnknownFailure()),
            used,
            used,
            const Ok(null),
          ];
          const begun = (uid: 'u1', dataGone: false, lostCode: 'code-1');
          expect(await attempt('code-1'), isA<DeletionUnknownFailure>());
          expect(memory.begun, begun);
          for (var i = 0; i < 2; i++) {
            expect(
              await attempt('code-1'),
              isA<AuthFailure>().having(
                (f) => f.code,
                'code',
                recentLoginRequiredCode,
              ),
            );
            expect(memory.begun, begun);
          }
          verifyNever(() => local.clear(any()));
          verifyNever(() => local.releaseWrites(any()));
          expect(await attempt('code-1'), isNull);
          verify(() => local.clear('u1')).called(1);
        },
      );

      test('another code refused as used is the one to send next', () async {
        answers = const [
          Err(DeletionUnknownFailure()),
          Err(AppleNotRevokedFailure('used', null, true)),
        ].toList();
        await attempt('code-1');
        expect(await attempt('code-2'), isA<DeletionUnknownFailure>());
        expect(memory.begun?.lostCode, 'code-2');
      });
    });

    for (final next in [null, 'guest']) {
      group('once Firebase ended the session itself (now: $next)', () {
        Future<Failure?> begin(Failure failure) async {
          when(() => account.deleteAccount())
              .thenAnswer((_) async => Err(failure));
          return (await delete()((uid: 'u1', appleCode: null))).failureOrNull;
        }

        test('a deletion nobody could tell of clears the device of its user '
            'and asks nothing, then a guest makes way for a new one', () async {
          expect(
            await begin(const DeletionUnknownFailure()),
            isA<DeletionUnknownFailure>(),
          );
          verifyNever(() => local.clear(any()));
          expect((await delete()((uid: next, appleCode: null))).isOk, isTrue);
          verifyInOrder([
            () => events.accountDelete(),
            () => local.clear('u1'),
            () => telemetry.forget('u1'),
            if (next != null) () => account.signOut(),
          ]);
          expect(memory.begun, isNull);
          verify(() => account.deleteAccount()).called(1);
          if (next == null) verifyNever(() => account.signOut());
          verify(() => local.holdWrites(any())).called(1);
          verifyNoMoreInteractions(local);
        });

        /// Trying again clears the device of u1 and ends the deletion.
        Future<void> expectCleared() async {
          clearInteractions(local);
          when(() => local.clear(any()))
              .thenAnswer((_) async => const Ok(null));
          expect((await delete()((uid: next, appleCode: null))).isOk, isTrue);
          expect(memory.begun, isNull);
          verifyInOrder([
            () => local.clear('u1'),
            () => telemetry.forget('u1'),
            if (next != null) () => account.signOut(),
          ]);
          verifyNoMoreInteractions(local);
          verify(() => account.deleteAccount()).called(1);
          if (next == null) verifyNever(() => account.signOut());
        }

        test('one whose data was known to be gone clears it again', () async {
          expect(
            await begin(const PartlyDeletedFailure()),
            isA<PartlyDeletedFailure>(),
          );
          verify(() => local.clear('u1')).called(1);
          await expectCleared();
        });

        test('one whose clean-up threw clears it now', () async {
          when(() => local.clear(any())).thenThrow(StateError('clear'));
          await expectLater(
            begin(const PartlyDeletedFailure()),
            throwsStateError,
          );
          await expectCleared();
        });

        test('one whose clean-up failed clears it now', () async {
          when(() => local.clear(any()))
              .thenAnswer((_) async => const Err(UnknownFailure()));
          expect(
            await begin(const PartlyDeletedFailure()),
            isA<PartlyDeletedFailure>(),
          );
          await expectCleared();
        });
      });
    }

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
