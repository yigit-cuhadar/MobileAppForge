import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forge_account/forge_account.dart';
import 'package:forge_auth/forge_auth.dart';
import 'package:forge_core/forge_core.dart';
import 'package:mocktail/mocktail.dart';

class MockAuthRepository extends Mock implements AuthRepository {}

class MockAccountRepository extends Mock implements AccountRepository {}

class MockLocalAccountData extends Mock implements LocalAccountData {}

class MockTelemetry extends Mock implements Telemetry {}

class MockAccountEvents extends Mock implements AccountEvents {}

void main() {
  const member = AuthUser(id: 'u1', email: 'a@b.co');
  const recentLogin = AuthFailure(
    recentLoginRequiredCode,
    code: recentLoginRequiredCode,
  );
  const wrongPassword = AuthFailure('wrong', code: 'invalid-credential');
  const closedSheet = AuthFailure('closed', code: cancelledCode);
  const otherAccount = AuthFailure('mismatch', code: 'user-mismatch');

  late MockAuthRepository auth;
  late MockAccountRepository account;
  late MockLocalAccountData local;
  late MockTelemetry telemetry;
  late MockAccountEvents events;
  late DeletionUnderway underway;

  /// The writes held and released, in order.
  late List<String> writes;

  /// Whether the router was held at each server call.
  late List<bool> heldAtCall;

  setUpAll(() => registerFallbackValue(SocialProvider.google));

  setUp(() {
    auth = MockAuthRepository();
    account = MockAccountRepository();
    local = MockLocalAccountData();
    telemetry = MockTelemetry();
    events = MockAccountEvents();
    when(() => events.accountDelete()).thenAnswer((_) async {});
    underway = DeletionUnderway();
    writes = [];
    heldAtCall = [];
    when(() => auth.currentUser).thenReturn(member);
    when(() => account.reachServer(any()))
        .thenAnswer((_) async => const Ok(null));
    when(() => account.deleteAccount(appleCode: any(named: 'appleCode')))
        .thenAnswer((_) async {
          heldAtCall.add(underway.value);
          return const Ok(null);
        });
    when(() => auth.reauthenticate(any()))
        .thenAnswer((_) async => const Ok(null));
    when(() => auth.reauthenticateWithProvider(any()))
        .thenAnswer((_) async => const Ok(null));
    when(() => account.signOut()).thenAnswer((_) async => const Ok(null));
    when(() => local.clear(any())).thenAnswer((_) async => const Ok(null));
    when(() => local.holdWrites(any())).thenAnswer(
      (call) async => writes.add('hold ${call.positionalArguments.first}'),
    );
    when(() => local.releaseWrites(any())).thenAnswer(
      (call) async => writes.add('release ${call.positionalArguments.first}'),
    );
    when(() => telemetry.forget(any())).thenAnswer((_) async => const Ok(null));
  });

  DeleteAccountCubit build() => DeleteAccountCubit(
    getCurrentUser: GetCurrentUser(auth),
    deleteAccount: DeleteUserAccount(
      account,
      local,
      telemetry,
      events,
      underway,
    ),
    reauthenticate: Reauthenticate(auth),
    reauthenticateWithProvider: ReauthenticateWithProvider(auth),
    reauthenticateWithAppleCode: ReauthenticateWithAppleCode(auth),
    underway: underway,
  );

  void failWith(Failure failure) =>
      when(() => account.deleteAccount(appleCode: any(named: 'appleCode')))
          .thenAnswer((_) async => Err(failure));

  const deleting = DeleteAccountState(DeleteStatus.deleting);
  const needsSignIn = DeleteAccountState(DeleteStatus.needsSignIn);
  const done = DeleteAccountState(DeleteStatus.done);

  /// [status] after an attempt that left [begun] behind: the page stays.
  Matcher after(DeleteStatus begun, DeleteStatus status) =>
      isA<DeleteAccountState>()
          .having((s) => s.status, 'status', status)
          .having((s) => s.begun, 'begun', begun)
          .having((s) => s.canLeave, 'canLeave', isFalse);
  final partlyDeleted = after(
    DeleteStatus.partlyDeleted,
    DeleteStatus.partlyDeleted,
  );
  final finishing = after(DeleteStatus.partlyDeleted, DeleteStatus.deleting);
  final unknown = after(DeleteStatus.unknown, DeleteStatus.unknown);
  final askingAgain = after(DeleteStatus.unknown, DeleteStatus.deleting);
  final askingSignIn = after(DeleteStatus.unknown, DeleteStatus.needsSignIn);

  test('the page may be left before and after a deletion, not during', () {
    expect(const DeleteAccountState(DeleteStatus.idle).canLeave, isTrue);
    expect(const DeleteAccountState(DeleteStatus.failed).canLeave, isTrue);
    expect(needsSignIn.canLeave, isTrue);
    expect(done.canLeave, isTrue);
    expect(deleting.canLeave, isFalse);
  });

  blocTest<DeleteAccountCubit, DeleteAccountState>(
    "holds the device's writes, deletes, clears the device, signs out",
    build: build,
    act: (cubit) => cubit.delete(),
    expect: () => [deleting, done],
    verify: (_) {
      expect(writes, ['hold u1']);
      expect(heldAtCall, [true]);
      expect(underway.value, isFalse);
      verifyInOrder([() => local.clear('u1'), () => account.signOut()]);
    },
  );

  blocTest<DeleteAccountCubit, DeleteAccountState>(
    'says so when the server cannot delete, and gives everything back',
    setUp: () => failWith(const DeletionUnavailableFailure()),
    build: build,
    act: (cubit) => cubit.delete(),
    expect: () => [
      deleting,
      const DeleteAccountState(
        DeleteStatus.failed,
        failure: DeletionUnavailableFailure(),
      ),
    ],
    verify: (_) {
      expect(writes, ['hold u1', 'release u1']);
      expect(underway.value, isFalse);
      verifyNever(() => local.clear(any()));
      verifyNever(() => account.signOut());
    },
  );

  blocTest<DeleteAccountCubit, DeleteAccountState>(
    'offline fails before anything is deleted',
    setUp: () => failWith(const NetworkFailure()),
    build: build,
    act: (cubit) => cubit.delete(),
    expect: () => [
      deleting,
      const DeleteAccountState(DeleteStatus.failed, failure: NetworkFailure()),
    ],
    verify: (_) => verifyNever(() => local.clear(any())),
  );

  blocTest<DeleteAccountCubit, DeleteAccountState>(
    'with only the sign-in left, the user stays held on the page and '
    'finishes on retry',
    setUp: () {
      final answers = [
        const Err<void>(PartlyDeletedFailure()),
        const Ok<void>(null),
      ];
      when(() => account.deleteAccount())
          .thenAnswer((_) async => answers.removeAt(0));
    },
    build: build,
    act: (cubit) async {
      await cubit.delete();
      expect(underway.value, isTrue);
      verifyNever(() => account.signOut());
      await cubit.delete();
    },
    expect: () => [
      deleting,
      const DeleteAccountState(
        DeleteStatus.partlyDeleted,
        failure: PartlyDeletedFailure(),
        begun: DeleteStatus.partlyDeleted,
      ),
      finishing,
      done,
    ],
    verify: (_) {
      expect(underway.value, isFalse);
      verify(() => account.signOut()).called(1);
      // The held writes never come back for a user whose data is gone.
      expect(writes, isNot(contains('release u1')));
    },
  );

  blocTest<DeleteAccountCubit, DeleteAccountState>(
    'with data gone, a retry that fails or needs a sign-in keeps the user '
    'held until it finishes',
    setUp: () {
      final answers = <Result<void>>[
        const Err(PartlyDeletedFailure()),
        const Err(NetworkFailure()),
        const Err(recentLogin),
        const Ok(null),
      ];
      when(() => account.deleteAccount())
          .thenAnswer((_) async => answers.removeAt(0));
    },
    build: build,
    act: (cubit) async {
      await cubit.delete();
      await cubit.delete();
      expect(underway.value, isTrue);
      await cubit.delete();
      expect(underway.value, isTrue);
      cubit.cancel();
      expect(underway.value, isTrue);
      await cubit.delete();
    },
    expect: () => [
      deleting,
      partlyDeleted,
      finishing,
      partlyDeleted,
      finishing,
      after(DeleteStatus.partlyDeleted, DeleteStatus.needsSignIn),
      partlyDeleted,
      finishing,
      done,
    ],
    verify: (_) {
      expect(underway.value, isFalse);
      expect(writes, isNot(contains('release u1')));
    },
  );

  blocTest<DeleteAccountCubit, DeleteAccountState>(
    'with the answer lost, the user stays held and nothing is cleared until '
    'an attempt tells',
    setUp: () {
      final answers = <Result<void>>[
        const Err(DeletionUnknownFailure()),
        const Err(NetworkFailure()),
        const Err(recentLogin),
        const Ok(null),
      ];
      when(() => account.deleteAccount())
          .thenAnswer((_) async => answers.removeAt(0));
    },
    build: build,
    act: (cubit) async {
      for (var i = 0; i < 3; i++) {
        await cubit.delete();
        expect(underway.value, isTrue);
      }
      cubit.cancel();
      expect(underway.value, isTrue);
      expect(writes, everyElement('hold u1'));
      verifyNever(() => local.clear(any()));
      await cubit.delete();
    },
    expect: () => [
      deleting,
      unknown,
      askingAgain,
      unknown,
      askingAgain,
      askingSignIn,
      unknown,
      askingAgain,
      done,
    ],
    verify: (_) {
      expect(underway.value, isFalse);
      expect(writes, everyElement('hold u1'));
      verifyInOrder([() => local.clear('u1'), () => account.signOut()]);
    },
  );

  for (final next in [null, const AuthUser(id: 'g2', isAnonymous: true)]) {
    blocTest<DeleteAccountCubit, DeleteAccountState>(
      'once Firebase ended the session of the user being deleted, trying '
      'again clears the device of them, lets the app start anew and '
      'deletes nobody else ($next)',
      setUp: () => failWith(const DeletionUnknownFailure()),
      build: build,
      act: (cubit) async {
        await cubit.delete();
        when(() => auth.currentUser).thenReturn(next);
        when(() => local.clear(any())).thenAnswer((_) async {
          expect(underway.value, isTrue);
          return const Ok(null);
        });
        await cubit.delete();
      },
      expect: () => [deleting, unknown, askingAgain, done],
      verify: (_) {
        verify(() => account.deleteAccount()).called(1);
        expect(underway.value, isFalse);
        verify(() => local.clear('u1')).called(1);
        verify(() => events.accountDelete()).called(1);
        next == null
            ? verifyNever(() => account.signOut())
            : verify(() => account.signOut()).called(1);
      },
    );
  }

  for (final (failure, begun, cleared) in const [
    (DeletionUnknownFailure(), DeleteStatus.unknown, 0),
    (PartlyDeletedFailure(), DeleteStatus.partlyDeleted, 1),
  ]) {
    test('$begun: signed in to another account since, trying again leaves '
        'that alone and gives them their own page', () async {
      failWith(failure);
      final cubit = build();
      addTearDown(cubit.close);
      await cubit.delete();
      expect(cubit.state, after(begun, begun));
      verify(() => account.deleteAccount()).called(1);
      cleared == 0
          ? verifyNever(() => local.clear(any()))
          : verify(() => local.clear('u1')).called(cleared);

      when(() => auth.currentUser)
          .thenReturn(const AuthUser(id: 'u2', email: 'c@d.co'));
      await cubit.delete();
      expect(cubit.state, const DeleteAccountState(DeleteStatus.idle));
      expect(underway.value, isFalse);
      verifyNever(() => account.deleteAccount());
      verifyNever(() => local.clear(any()));
      verifyNever(() => account.signOut());

      // Then a deletion of their own.
      failWith(const NetworkFailure());
      await cubit.delete();
      expect(cubit.state.status, DeleteStatus.failed);
      expect(cubit.state.canLeave, isTrue);
      expect(writes, ['hold u1', 'hold u2', 'release u2']);
    });
  }

  group("an attempt in which the app's own part throws", () {
    late DeleteAccountCubit cubit;
    setUp(() => cubit = build());
    tearDown(() => cubit.close());

    /// Neither the app nor a page opened again waits for it.
    Future<void> expectForgotten(DeleteStatus status) async {
      expect(cubit.state.status, status);
      final again = build();
      addTearDown(again.close);
      expect(again.state.status, isNot(DeleteStatus.deleting));
    }

    test('before the server is asked, or once it refused, fails', () async {
      when(() => local.holdWrites(any())).thenThrow(StateError('hold'));
      await cubit.delete();
      await expectForgotten(DeleteStatus.failed);
      expect(underway.value, isFalse);
      verifyNever(() => account.deleteAccount());

      when(() => local.holdWrites(any())).thenAnswer((_) async {});
      when(() => local.releaseWrites(any())).thenThrow(StateError('release'));
      failWith(const NetworkFailure());
      await cubit.delete();
      await expectForgotten(DeleteStatus.failed);
      expect(underway.value, isFalse);
    });

    test('after the server deleted the account, is to be finished', () async {
      when(() => local.clear(any())).thenThrow(StateError('clear'));
      await cubit.delete();
      await expectForgotten(DeleteStatus.partlyDeleted);
      expect(underway.value, isTrue);
      verifyNever(() => account.signOut());

      when(() => local.clear(any())).thenAnswer((_) async => const Ok(null));
      await cubit.delete();
      expect(cubit.state, done);
      expect(underway.value, isFalse);
      verify(() => account.signOut()).called(1);
    });
  });

  group('the page opened again before the deletion ended', () {
    /// The page left for another without asking, and opened again.
    Future<DeleteAccountCubit> reopen(DeleteAccountCubit cubit) async {
      await cubit.close();
      final next = build();
      addTearDown(next.close);
      return next;
    }

    for (final (failure, begun, clears) in const [
      (PartlyDeletedFailure(), DeleteStatus.partlyDeleted, 1),
      (DeletionUnknownFailure(), DeleteStatus.unknown, 0),
    ]) {
      test('$begun: goes on with it, and an attempt that fails keeps the '
          'user held', () async {
        failWith(failure);
        final first = build();
        await first.delete();
        final cubit = await reopen(first);
        expect(cubit.state, after(begun, begun));

        when(() => account.reachServer(any()))
            .thenAnswer((_) async => const Err(NetworkFailure()));
        failWith(const NetworkFailure());
        await cubit.delete();
        expect(cubit.state, after(begun, begun));
        expect(underway.value, isTrue);
        expect(writes, isNot(contains('release u1')));
        verifyNever(() => account.signOut());
        clears == 0
            ? verifyNever(() => local.clear(any()))
            : verify(() => local.clear('u1')).called(clears);

        when(() => account.deleteAccount())
            .thenAnswer((_) async => const Ok(null));
        await cubit.delete();
        expect(cubit.state, done);
        expect(underway.value, isFalse);
        verify(() => local.clear('u1')).called(1);
        verify(() => account.signOut()).called(1);
      });
    }

    test("sends the lost call's Apple code again", () async {
      failWith(const DeletionUnknownFailure());
      when(() => auth.reauthenticateWithAppleCode())
          .thenAnswer((_) async => const Ok('code-1'));
      final first = build();
      await first.deleteWithApple();
      final cubit = await reopen(first);
      await cubit.delete();
      verify(() => account.deleteAccount(appleCode: 'code-1')).called(2);
    });

    for (final (answer, status, held) in const [
      (Ok<void>(null), DeleteStatus.done, false),
      (Err<void>(NetworkFailure()), DeleteStatus.failed, false),
      (Err<void>(PartlyDeletedFailure()), DeleteStatus.partlyDeleted, true),
    ]) {
      test('left while an attempt runs and not opened again, the app goes on '
          'as that ends ($status)', () async {
        final server = Completer<Result<void>>();
        when(() => account.deleteAccount()).thenAnswer((_) => server.future);
        final cubit = build();
        final running = cubit.delete();
        await pumpEventQueue();
        await cubit.close();
        expect(underway.value, isTrue);
        server.complete(answer);
        await running;
        expect(underway.value, held);
      });

      test('while an attempt runs, shows how that ends and starts no other '
          '($status)', () async {
        final server = Completer<Result<void>>();
        when(() => account.deleteAccount()).thenAnswer((_) => server.future);
        final first = build();
        final running = first.delete();
        await pumpEventQueue();
        final cubit = await reopen(first);
        expect(cubit.state, deleting);
        await cubit.delete();

        server.complete(answer);
        await running;
        await pumpEventQueue();
        expect(cubit.state.status, status);
        expect(underway.value, held);
        verify(() => account.deleteAccount()).called(1);
      });
    }
  });

  blocTest<DeleteAccountCubit, DeleteAccountState>(
    'asks for the password when the sign-in is too old, then deletes',
    setUp: () {
      final answers = [const Err<void>(recentLogin), const Ok<void>(null)];
      when(() => account.deleteAccount())
          .thenAnswer((_) async => answers.removeAt(0));
    },
    build: build,
    act: (cubit) async {
      await cubit.delete();
      await cubit.confirmPassword('secret');
    },
    expect: () => [deleting, needsSignIn, deleting, done],
    verify: (_) {
      verify(() => auth.reauthenticate('secret')).called(1);
      verify(() => account.deleteAccount()).called(2);
    },
  );

  blocTest<DeleteAccountCubit, DeleteAccountState>(
    'a wrong password asks again and deletes nothing',
    setUp: () {
      failWith(recentLogin);
      when(() => auth.reauthenticate(any()))
          .thenAnswer((_) async => const Err(wrongPassword));
    },
    build: build,
    act: (cubit) async {
      await cubit.delete();
      await cubit.confirmPassword('nope');
    },
    expect: () => [
      deleting,
      needsSignIn,
      deleting,
      const DeleteAccountState(
        DeleteStatus.needsSignIn,
        failure: wrongPassword,
      ),
    ],
    verify: (_) => verify(() => account.deleteAccount()).called(1),
  );

  blocTest<DeleteAccountCubit, DeleteAccountState>(
    'signs in again with a provider when the sign-in is too old, then '
    'deletes',
    setUp: () {
      final answers = [const Err<void>(recentLogin), const Ok<void>(null)];
      when(() => account.deleteAccount())
          .thenAnswer((_) async => answers.removeAt(0));
    },
    build: build,
    act: (cubit) async {
      await cubit.delete();
      await cubit.confirmWithProvider(SocialProvider.google);
    },
    expect: () => [deleting, needsSignIn, deleting, done],
    verify: (_) {
      verify(() => auth.reauthenticateWithProvider(SocialProvider.google))
          .called(1);
      verify(() => account.deleteAccount()).called(2);
    },
  );

  blocTest<DeleteAccountCubit, DeleteAccountState>(
    'signing in again with Apple deletes with its fresh code',
    setUp: () {
      final answers = [const Err<void>(recentLogin), const Ok<void>(null)];
      when(() => account.deleteAccount(appleCode: any(named: 'appleCode')))
          .thenAnswer((_) async => answers.removeAt(0));
      when(() => auth.reauthenticateWithAppleCode())
          .thenAnswer((_) async => const Ok('code-1'));
    },
    build: build,
    act: (cubit) async {
      await cubit.delete();
      await cubit.confirmWithProvider(SocialProvider.apple);
    },
    expect: () => [deleting, needsSignIn, deleting, done],
    verify: (_) {
      verify(() => account.deleteAccount(appleCode: 'code-1')).called(1);
      verifyNever(() => auth.reauthenticateWithProvider(any()));
    },
  );

  blocTest<DeleteAccountCubit, DeleteAccountState>(
    'a closed provider sheet asks again, says nothing and deletes nothing',
    setUp: () {
      failWith(recentLogin);
      when(() => auth.reauthenticateWithProvider(any()))
          .thenAnswer((_) async => const Err(closedSheet));
    },
    build: build,
    act: (cubit) async {
      await cubit.delete();
      await cubit.confirmWithProvider(SocialProvider.google);
    },
    expect: () => [deleting, needsSignIn, deleting, needsSignIn],
    verify: (_) => verify(() => account.deleteAccount()).called(1),
  );

  blocTest<DeleteAccountCubit, DeleteAccountState>(
    'another account at the provider asks again with the failure',
    setUp: () {
      failWith(recentLogin);
      when(() => auth.reauthenticateWithProvider(any()))
          .thenAnswer((_) async => const Err(otherAccount));
    },
    build: build,
    act: (cubit) async {
      await cubit.delete();
      await cubit.confirmWithProvider(SocialProvider.google);
    },
    expect: () => [
      deleting,
      needsSignIn,
      deleting,
      const DeleteAccountState(DeleteStatus.needsSignIn, failure: otherAccount),
    ],
    verify: (_) => verify(() => account.deleteAccount()).called(1),
  );

  blocTest<DeleteAccountCubit, DeleteAccountState>(
    'cancelling the sign-in prompt goes back without deleting',
    setUp: () => failWith(recentLogin),
    build: build,
    act: (cubit) async {
      await cubit.delete();
      cubit.cancel();
    },
    expect: () => [
      deleting,
      needsSignIn,
      const DeleteAccountState(DeleteStatus.idle),
    ],
  );

  blocTest<DeleteAccountCubit, DeleteAccountState>(
    'a second tap while deleting, or after it is done, is ignored',
    build: build,
    act: (cubit) async {
      await Future.wait([cubit.delete(), cubit.delete()]);
      await cubit.delete();
    },
    expect: () => [deleting, done],
    verify: (_) => verify(() => account.deleteAccount()).called(1),
  );

  blocTest<DeleteAccountCubit, DeleteAccountState>(
    'fails without a signed-in user',
    setUp: () => when(() => auth.currentUser).thenReturn(null),
    build: build,
    act: (cubit) => cubit.delete(),
    expect: () => [
      deleting,
      isA<DeleteAccountState>()
          .having((s) => s.status, 'status', DeleteStatus.failed)
          .having((s) => s.failure, 'failure', isA<AuthFailure>()),
    ],
    verify: (_) {
      verifyNever(() => account.deleteAccount());
      expect(underway.value, isFalse);
    },
  );

  group('deleteWithApple', () {
    setUp(
      () =>
          when(() => auth.reauthenticateWithAppleCode())
              .thenAnswer((_) async => const Ok('code-1')),
    );

    blocTest<DeleteAccountCubit, DeleteAccountState>(
      'signs in again with Apple, then deletes with its code for the server '
      'to revoke',
      build: build,
      act: (cubit) => cubit.deleteWithApple(),
      expect: () => [deleting, done],
      verify: (_) {
        verifyInOrder([
          () => auth.reauthenticateWithAppleCode(),
          () => account.deleteAccount(appleCode: 'code-1'),
        ]);
      },
    );

    blocTest<DeleteAccountCubit, DeleteAccountState>(
      'a closed Apple sheet deletes nothing and says nothing',
      setUp: () => when(() => auth.reauthenticateWithAppleCode()).thenAnswer(
        (_) async => const Err(AuthFailure('closed', code: cancelledCode)),
      ),
      build: build,
      act: (cubit) => cubit.deleteWithApple(),
      expect: () => [deleting, const DeleteAccountState(DeleteStatus.idle)],
      verify: (_) => verifyNever(
        () => account.deleteAccount(appleCode: any(named: 'appleCode')),
      ),
    );

    blocTest<DeleteAccountCubit, DeleteAccountState>(
      'a failed Apple sign-in deletes nothing and fails',
      setUp: () => when(() => auth.reauthenticateWithAppleCode()).thenAnswer(
        (_) async => const Err(AuthFailure('other', code: 'user-mismatch')),
      ),
      build: build,
      act: (cubit) => cubit.deleteWithApple(),
      expect: () => [
        deleting,
        isA<DeleteAccountState>()
            .having((s) => s.status, 'status', DeleteStatus.failed)
            .having((s) => s.failure, 'failure', isA<AppleRevokeFailure>()),
      ],
      verify: (_) => verifyNever(
        () => account.deleteAccount(appleCode: any(named: 'appleCode')),
      ),
    );

    blocTest<DeleteAccountCubit, DeleteAccountState>(
      "after a lost answer, trying again sends the lost call's code; once "
      'that is refused as used, signs in with Apple again for a new one',
      setUp: () {
        const used = Err<void>(AppleNotRevokedFailure('used', null, true));
        final answers = <Result<void>>[
          const Err(DeletionUnknownFailure()),
          const Err(DeletionUnknownFailure()),
          used,
          used,
          const Ok(null),
        ];
        when(() => account.deleteAccount(appleCode: any(named: 'appleCode')))
            .thenAnswer((_) async => answers.removeAt(0));
        final codes = ['code-1', 'code-2'];
        when(() => auth.reauthenticateWithAppleCode())
            .thenAnswer((_) async => Ok(codes.removeAt(0)));
      },
      build: build,
      act: (cubit) async {
        await cubit.deleteWithApple();
        await cubit.delete();
        await cubit.delete();
        cubit.cancel();
        await cubit.delete();
        await cubit.confirmWithProvider(SocialProvider.apple);
      },
      expect: () => [
        deleting,
        unknown,
        askingAgain,
        unknown,
        askingAgain,
        askingSignIn,
        unknown,
        askingAgain,
        askingSignIn,
        askingAgain,
        done,
      ],
      verify: (_) {
        verify(() => account.deleteAccount(appleCode: 'code-1')).called(4);
        verify(() => account.deleteAccount(appleCode: 'code-2')).called(1);
        verifyNever(() => account.deleteAccount());
        expect(writes, isNot(contains('release u1')));
      },
    );

    blocTest<DeleteAccountCubit, DeleteAccountState>(
      'Apple refusing the revocation fails with nothing deleted',
      setUp: () => failWith(const AppleNotRevokedFailure()),
      build: build,
      act: (cubit) => cubit.deleteWithApple(),
      expect: () => [
        deleting,
        const DeleteAccountState(
          DeleteStatus.failed,
          failure: AppleNotRevokedFailure(),
        ),
      ],
      verify: (_) {
        expect(writes, ['hold u1', 'release u1']);
        verifyNever(() => local.clear(any()));
      },
    );
  });
}
