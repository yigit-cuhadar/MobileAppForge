import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forge_account/forge_account.dart';
import 'package:forge_account/src/data/firestore_sync_repository.dart';
import 'package:forge_auth/forge_auth.dart';
import 'package:forge_core/forge_core.dart';
import 'package:mocktail/mocktail.dart';

class MockFirestore extends Mock implements FirebaseFirestore {}

class MockAuthRepository extends Mock implements AuthRepository {}

class MockAccountRepository extends Mock implements AccountRepository {}

class MockLocalAccountData extends Mock implements LocalAccountData {}

class MockTelemetry extends Mock implements Telemetry {}

class MockAccountEvents extends Mock implements AccountEvents {}

void main() {
  late MockFirestore firestore;
  late StreamController<void> inSync;
  late DeletionUnderway underway;
  late SyncStatusCubit cubit;

  /// How often Firestore was asked for its pending writes.
  late int asked;

  setUp(() {
    firestore = MockFirestore();
    inSync = StreamController<void>.broadcast(sync: true);
    underway = DeletionUnderway();
    asked = 0;
    when(() => firestore.snapshotsInSync()).thenAnswer((_) => inSync.stream);
    when(() => firestore.waitForPendingWrites())
        .thenAnswer((_) async => asked++);
  });

  SyncStatusCubit build() => cubit = SyncStatusCubit(
    watchBackedUp: WatchBackedUp(FirestoreSyncRepository(firestore)),
    deletionUnderway: underway,
  );

  tearDown(() async {
    await cubit.close();
    await inSync.close();
  });

  test('asks Firestore nothing while a deletion is underway, and again '
      'after it', () async {
    build();
    await pumpEventQueue();
    expect(cubit.state, SyncStatus.backedUp);
    expect(asked, 1);

    underway.value = true;
    // At once, not once a cancel has been heard of.
    expect(inSync.hasListener, isFalse);
    inSync.add(null);
    await pumpEventQueue();
    expect(cubit.state, SyncStatus.checking);
    expect(asked, 1);

    underway.value = false;
    await pumpEventQueue();
    expect(cubit.state, SyncStatus.backedUp);
    expect(asked, 2);
  });

  test('created during a deletion, it waits for its end', () async {
    underway.value = true;
    build();
    await pumpEventQueue();
    expect(inSync.hasListener, isFalse);
    expect(asked, 0);
    underway.value = false;
    await pumpEventQueue();
    expect(cubit.state, SyncStatus.backedUp);
  });

  test('closed, it follows the deletions no more', () async {
    await build().close();
    underway
      ..value = true
      ..value = false;
    expect(inSync.hasListener, isFalse);
  });

  test('a deletion stops it before the server is asked, and until the app '
      'has cleared the device and the user is signed out', () async {
    build();
    await pumpEventQueue();
    asked = 0;
    final steps = <String>[];
    Future<void> step(String name) async {
      steps.add('$name ${inSync.hasListener}');
      // Firestore settles whenever the server's deletion reaches a listener.
      inSync.add(null);
      await pumpEventQueue();
    }

    final auth = MockAuthRepository();
    final account = MockAccountRepository();
    final local = MockLocalAccountData();
    final telemetry = MockTelemetry();
    final events = MockAccountEvents();
    when(() => auth.currentUser)
        .thenReturn(const AuthUser(id: 'u1', email: 'a@b.co'));
    when(() => local.holdWrites(any())).thenAnswer((_) => step('hold'));
    when(() => account.reachServer(any()))
        .thenAnswer((_) async => const Ok(null));
    when(() => account.deleteAccount()).thenAnswer((_) async {
      await step('delete');
      return const Ok(null);
    });
    when(() => events.accountDelete()).thenAnswer((_) async {});
    when(() => local.clear(any())).thenAnswer((_) async {
      await step('clear');
      return const Ok(null);
    });
    when(() => telemetry.forget(any())).thenAnswer((_) async => const Ok(null));
    when(() => account.signOut()).thenAnswer((_) async {
      await step('sign out');
      return const Ok(null);
    });
    final deletion = DeleteAccountCubit(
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
    await deletion.delete();
    await deletion.close();

    expect(steps, [
      'hold false',
      'delete false',
      'clear false',
      'sign out false',
    ]);
    expect(asked, 1, reason: 'once, listening again after the sign-out');
    expect(inSync.hasListener, isTrue);
  });
}
