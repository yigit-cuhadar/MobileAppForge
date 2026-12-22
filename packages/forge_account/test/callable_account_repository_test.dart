import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart' hide Result;
import 'package:flutter_test/flutter_test.dart';
import 'package:forge_account/forge_account.dart';
import 'package:forge_account/src/data/callable_account_repository.dart';
import 'package:forge_auth/forge_auth.dart';
import 'package:forge_core/forge_core.dart';
import 'package:mocktail/mocktail.dart';

class MockFunctions extends Mock implements FirebaseFunctions {}

class MockCallable extends Mock implements HttpsCallable {}

class MockCallableResult extends Mock implements HttpsCallableResult<void> {}

class MockAuth extends Mock implements AuthRepository {}

class MockFirestore extends Mock implements FirebaseFirestore {}

class FunctionsError extends FirebaseFunctionsException {
  FunctionsError(String code, {String? reason, bool? invalidGrant})
    : super(
        code: code,
        message: 'error',
        details: reason == null
            ? null
            : {'reason': reason, 'invalidGrant': ?invalidGrant},
      );
}

void main() {
  late MockFunctions functions;
  late MockCallable callable;
  late MockAuth auth;
  late MockFirestore firestore;
  late CallableAccountRepository repository;

  setUp(() {
    functions = MockFunctions();
    callable = MockCallable();
    auth = MockAuth();
    firestore = MockFirestore();
    repository = CallableAccountRepository(
      functions,
      auth,
      firestore,
      function: 'deleteAccount',
      userCollection: 'users',
      pendingWritesWait: const Duration(milliseconds: 50),
      askAgainAfter: Duration.zero,
    );
    when(() => firestore.waitForPendingWrites()).thenAnswer((_) async {});
    when(() => functions.httpsCallable('deleteAccount')).thenReturn(callable);
    when(() => callable.call<void>())
        .thenAnswer((_) async => MockCallableResult());
  });

  group('deleteAccount', () {
    test('sends pending writes, then calls the function', () async {
      expect((await repository.deleteAccount()).isOk, isTrue);
      verifyInOrder([
        () => firestore.waitForPendingWrites(),
        () => callable.call<void>(),
      ]);
      verifyNever(() => auth.signOut());
    });

    test('sends the Apple code when given', () async {
      when(() => callable.call<void>(any()))
          .thenAnswer((_) async => MockCallableResult());
      expect(
        (await repository.deleteAccount(appleCode: 'code-1')).isOk,
        isTrue,
      );
      verify(() => callable.call<void>({'appleCode': 'code-1'})).called(1);
    });

    test('offline, nothing is asked of the server', () async {
      when(() => firestore.waitForPendingWrites())
          .thenAnswer((_) => Completer<void>().future);
      expect(
        (await repository.deleteAccount()).failureOrNull,
        isA<NetworkFailure>(),
      );
      verifyNever(() => callable.call<void>());
    });

    test('a function not deployed or not callable is unavailable', () async {
      for (final code in ['not-found', 'permission-denied']) {
        when(() => callable.call<void>()).thenThrow(FunctionsError(code));
        expect(
          (await repository.deleteAccount()).failureOrNull,
          isA<DeletionUnavailableFailure>(),
        );
      }
    });

    test('the reason in the details decides, not the message', () async {
      when(() => callable.call<void>()).thenThrow(
        FunctionsError('failed-precondition', reason: 'recent-sign-in'),
      );
      expect(
        (await repository.deleteAccount()).failureOrNull,
        isA<AuthFailure>().having(
          (f) => f.code,
          'code',
          recentLoginRequiredCode,
        ),
      );
      when(() => callable.call<void>())
          .thenThrow(FunctionsError('internal', reason: 'sign-in-not-deleted'));
      expect(
        (await repository.deleteAccount()).failureOrNull,
        isA<PartlyDeletedFailure>(),
      );
      when(() => callable.call<void>(any())).thenThrow(
        FunctionsError('failed-precondition', reason: 'apple-revoke-failed'),
      );
      expect(
        (await repository.deleteAccount(appleCode: 'code-1')).failureOrNull,
        isA<AppleNotRevokedFailure>(),
      );
    });

    test('a lost answer is asked for again, which finishes or confirms the '
        'deletion', () async {
      for (final code in [
        'internal',
        'unknown',
        'unavailable',
        'deadline-exceeded',
      ]) {
        final answers = <Object?>[FunctionsError(code), null];
        when(() => callable.call<void>()).thenAnswer((_) async {
          if (answers.removeAt(0) case final Object error) throw error;
          return MockCallableResult();
        });
        expect((await repository.deleteAccount()).isOk, isTrue, reason: code);
        expect(answers, isEmpty);
      }
    });

    test('the second answer counts, once', () async {
      final answers = [
        FunctionsError('unknown'),
        FunctionsError('internal', reason: 'sign-in-not-deleted'),
      ];
      when(() => callable.call<void>())
          .thenAnswer((_) async => throw answers.removeAt(0));
      expect(
        (await repository.deleteAccount()).failureOrNull,
        isA<PartlyDeletedFailure>(),
      );
      verify(() => callable.call<void>()).called(2);
    });

    test('after a lost answer, a refusal of the second call does not tell '
        'how the first went', () async {
      for (final (code, reason) in [
        ('unknown', null),
        ('internal', null),
        ('unauthenticated', null),
        ('failed-precondition', 'recent-sign-in'),
        ('internal', 'nothing-deleted'),
        // Apple out of reach, or a server that does not say why.
        ('failed-precondition', 'apple-revoke-failed'),
      ]) {
        final answers = [
          FunctionsError('unavailable'),
          FunctionsError(code, reason: reason),
        ];
        when(() => callable.call<void>(any()))
            .thenAnswer((_) async => throw answers.removeAt(0));
        expect(
          (await repository.deleteAccount(appleCode: 'code-1')).failureOrNull,
          isA<DeletionUnknownFailure>(),
          reason: '$code $reason',
        );
        expect(answers, isEmpty);
      }
    });

    test('a refusal is an answer, not asked again', () async {
      for (final (code, reason) in [
        ('failed-precondition', 'recent-sign-in'),
        ('internal', 'sign-in-not-deleted'),
        ('internal', 'nothing-deleted'),
        ('failed-precondition', 'apple-revoke-failed'),
        ('unauthenticated', null),
        ('not-found', null),
      ]) {
        when(() => callable.call<void>())
            .thenThrow(FunctionsError(code, reason: reason));
        expect((await repository.deleteAccount()).isOk, isFalse);
        verify(() => callable.call<void>()).called(1);
      }
    });

    test('an Apple code spent by the lost call does not tell whether it '
        'deleted', () async {
      final answers = [
        FunctionsError('unknown'),
        FunctionsError(
          'failed-precondition',
          reason: 'apple-revoke-failed',
          invalidGrant: true,
        ),
      ];
      when(() => callable.call<void>(any()))
          .thenAnswer((_) async => throw answers.removeAt(0));
      expect(
        (await repository.deleteAccount(appleCode: 'code-1')).failureOrNull,
        isA<DeletionUnknownFailure>().having(
          (f) => f.cause,
          'cause',
          isA<AppleNotRevokedFailure>().having(
            (f) => f.codeUsed,
            'codeUsed',
            isTrue,
          ),
        ),
      );
      verify(() => callable.call<void>({'appleCode': 'code-1'})).called(2);
    });

    test(
      'a code Apple refused in the only call is no more than that',
      () async {
        for (final invalidGrant in [true, false, null]) {
          when(() => callable.call<void>(any())).thenThrow(
            FunctionsError(
              'failed-precondition',
              reason: 'apple-revoke-failed',
              invalidGrant: invalidGrant,
            ),
          );
          expect(
            (await repository.deleteAccount(appleCode: 'code-1')).failureOrNull,
            isA<AppleNotRevokedFailure>().having(
              (f) => f.codeUsed,
              'codeUsed',
              invalidGrant ?? false,
            ),
          );
        }
      },
    );

    test('other errors map as Firebase errors', () async {
      when(() => callable.call<void>())
          .thenThrow(FunctionsError('failed-precondition'));
      expect(
        (await repository.deleteAccount()).failureOrNull,
        isA<UnknownFailure>(),
      );
    });
  });

  test("signs out through forge_auth, which forgets the session's "
      'sign-ins', () async {
    when(() => auth.signOut()).thenAnswer((_) async => const Ok(null));
    expect((await repository.signOut()).isOk, isTrue);
    verify(() => auth.signOut()).called(1);
  });
}
