// A deletion from the page's cubit down to Firebase, with the connection
// missing from the start or lost on the way.
import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart' hide Result;
import 'package:flutter_test/flutter_test.dart';
import 'package:forge_account/forge_account.dart';
import 'package:forge_account/src/data/callable_account_repository.dart';
import 'package:forge_auth/forge_auth.dart';
import 'package:forge_core/forge_core.dart';
import 'package:mocktail/mocktail.dart';

class MockAuthRepository extends Mock implements AuthRepository {}

class MockFunctions extends Mock implements FirebaseFunctions {}

class MockCallable extends Mock implements HttpsCallable {}

class MockCallableResult extends Mock implements HttpsCallableResult<void> {}

class MockFirestore extends Mock implements FirebaseFirestore {}

// ignore: subtype_of_sealed_class
class MockCollection extends Mock
    implements CollectionReference<Map<String, dynamic>> {}

// ignore: subtype_of_sealed_class
class MockDocument extends Mock
    implements DocumentReference<Map<String, dynamic>> {}

// ignore: subtype_of_sealed_class
class MockSnapshot extends Mock
    implements DocumentSnapshot<Map<String, dynamic>> {}

class MockLocalAccountData extends Mock implements LocalAccountData {}

class MockTelemetry extends Mock implements Telemetry {}

class MockAccountEvents extends Mock implements AccountEvents {}

typedef Snapshot = DocumentSnapshot<Map<String, dynamic>>;

void main() {
  late MockAuthRepository auth;
  late MockCallable callable;
  late MockFirestore firestore;
  late MockDocument document;
  late DeletionUnderway underway;
  late CallableAccountRepository repository;
  late DeleteAccountCubit cubit;

  /// The hold, its release and the clearing of the device, in order.
  late List<String> device;

  final unavailable = FirebaseException(
    plugin: 'cloud_firestore',
    code: 'unavailable',
  );
  final lost = FirebaseFunctionsException(message: 'lost', code: 'unknown');

  setUpAll(() => registerFallbackValue(const GetOptions()));

  setUp(() {
    auth = MockAuthRepository();
    callable = MockCallable();
    firestore = MockFirestore();
    document = MockDocument();
    underway = DeletionUnderway();
    device = [];
    final functions = MockFunctions();
    final users = MockCollection();
    final local = MockLocalAccountData();
    final telemetry = MockTelemetry();
    final events = MockAccountEvents();
    when(() => auth.currentUser)
        .thenReturn(const AuthUser(id: 'u1', email: 'a@b.co'));
    when(() => auth.signOut()).thenAnswer((_) async => const Ok(null));
    when(() => functions.httpsCallable('deleteAccount')).thenReturn(callable);
    when(() => firestore.collection('users')).thenReturn(users);
    when(() => users.doc('u1')).thenReturn(document);
    when(() => local.holdWrites('u1'))
        .thenAnswer((_) async => device.add('hold'));
    when(() => local.releaseWrites('u1'))
        .thenAnswer((_) async => device.add('release'));
    when(() => local.clear('u1')).thenAnswer((_) async {
      device.add('clear');
      return const Ok(null);
    });
    when(() => telemetry.forget('u1')).thenAnswer((_) async => const Ok(null));
    when(() => events.accountDelete()).thenAnswer((_) async {});
    repository = CallableAccountRepository(
      functions,
      auth,
      firestore,
      function: 'deleteAccount',
      userCollection: 'users',
      reachWait: const Duration(milliseconds: 50),
      pendingWritesWait: const Duration(milliseconds: 50),
      askAgainAfter: Duration.zero,
    );
    cubit = DeleteAccountCubit(
      getCurrentUser: GetCurrentUser(auth),
      deleteAccount: DeleteUserAccount(
        repository,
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
  });

  tearDown(() => cubit.close());

  void onRead(Future<Snapshot> Function() answer) =>
      when(() => document.get(any())).thenAnswer((_) => answer());
  void onCall(Object? Function() error) =>
      when(() => callable.call<void>()).thenAnswer((_) async {
        if (error() case final error?) throw error;
        return MockCallableResult();
      });
  void pendingWrites({required bool sent}) =>
      when(() => firestore.waitForPendingWrites())
          .thenAnswer((_) => sent ? Future.value() : Completer<void>().future);

  /// As main told them: offline, nothing deleted, everything as before.
  void expectOffline() {
    expect(cubit.state.status, DeleteStatus.failed);
    expect(cubit.state.failure, isA<NetworkFailure>());
    expect(cubit.state.canLeave, isTrue);
    expect(underway.value, isFalse);
    expect(device, ['hold', 'release']);
    verifyNever(() => callable.call<void>());
  }

  for (final (writes, sent) in [('no', true), ('some', false)]) {
    test('offline from the start with $writes pending writes, nothing is '
        'asked for or held', () async {
      pendingWrites(sent: sent);
      onRead(() async => throw unavailable);
      onCall(() => lost);
      await cubit.delete();
      expectOffline();
      final options =
          verify(() => document.get(captureAny())).captured.single
              as GetOptions;
      expect(options.source, Source.server);
    });

    test('a read without an answer is offline too, with $writes pending '
        'writes', () async {
      pendingWrites(sent: sent);
      onRead(() => Completer<Snapshot>().future);
      onCall(() => lost);
      await cubit.delete();
      expectOffline();
    });
  }

  test('the connection lost before the pending writes went, nothing is asked '
      'for or held', () async {
    pendingWrites(sent: false);
    onRead(() async => MockSnapshot());
    onCall(() => lost);
    await cubit.delete();
    expectOffline();
  });

  test('the connection lost between the check and the call: nobody can tell, '
      'and trying again asks the function alone', () async {
    pendingWrites(sent: true);
    onRead(() async => MockSnapshot());
    onCall(() => lost);
    await cubit.delete();
    expect(cubit.state.status, DeleteStatus.unknown);
    expect(underway.value, isTrue);
    expect(device, ['hold']);

    // Still offline.
    onRead(() async => throw unavailable);
    await cubit.delete();
    expect(cubit.state.status, DeleteStatus.unknown);
    expect(device, ['hold', 'hold']);

    // Back, before Firestore has noticed.
    onCall(() => null);
    await cubit.delete();
    expect(cubit.state.status, DeleteStatus.done);
    expect(underway.value, isFalse);
    expect(device, ['hold', 'hold', 'hold', 'clear']);
    verify(() => document.get(any())).called(1);
  });

  test('partly deleted, trying again does not check first either', () async {
    pendingWrites(sent: true);
    onRead(() async => MockSnapshot());
    onCall(
      () => FirebaseFunctionsException(
        message: 'left',
        code: 'internal',
        details: {'reason': 'sign-in-not-deleted'},
      ),
    );
    await cubit.delete();
    expect(cubit.state.status, DeleteStatus.partlyDeleted);
    onRead(() async => throw unavailable);
    onCall(() => null);
    await cubit.delete();
    expect(cubit.state.status, DeleteStatus.done);
    verify(() => document.get(any())).called(1);
  });

  test('a read the server refuses has reached it', () async {
    for (final code in ['permission-denied', 'unauthenticated', 'internal']) {
      onRead(
        () async =>
            throw FirebaseException(plugin: 'cloud_firestore', code: code),
      );
      expect((await repository.reachServer('u1')).isOk, isTrue, reason: code);
    }
  });
}
