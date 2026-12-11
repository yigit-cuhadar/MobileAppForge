import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:forge_auth/forge_auth.dart';
import 'package:forge_auth/src/data/preferences_install_marker.dart';
import 'package:forge_core/forge_core.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

class MockAuthRepository extends Mock implements AuthRepository {}

class MockInstallMarker extends Mock implements InstallMarker {}

void main() {
  const user = AuthUser(id: 'u1', isAnonymous: true);
  late MockAuthRepository repository;
  late MockInstallMarker marker;
  late SignOutAfterReinstall signOutAfterReinstall;

  setUp(() {
    repository = MockAuthRepository();
    marker = MockInstallMarker();
    signOutAfterReinstall = SignOutAfterReinstall(repository, marker);
    when(() => marker.mark()).thenAnswer((_) async => const Ok(null));
    when(() => repository.signOut()).thenAnswer((_) async => const Ok(null));
  });

  group('SignOutAfterReinstall', () {
    test('without the mark, signs out the user once and marks', () async {
      when(() => marker.isMarked()).thenAnswer((_) async => const Ok(false));
      when(() => repository.currentUser).thenReturn(user);

      await signOutAfterReinstall();
      await signOutAfterReinstall();

      verify(() => repository.signOut()).called(1);
      verify(() => marker.mark()).called(1);
    });

    test('with the mark, leaves the session as it is', () async {
      when(() => marker.isMarked()).thenAnswer((_) async => const Ok(true));
      when(() => repository.currentUser).thenReturn(user);

      await signOutAfterReinstall();

      verifyNever(() => repository.signOut());
      verifyNever(() => marker.mark());
    });

    test('without a user, only marks', () async {
      when(() => marker.isMarked()).thenAnswer((_) async => const Ok(false));
      when(() => repository.currentUser).thenReturn(null);

      await signOutAfterReinstall();

      verifyNever(() => repository.signOut());
      verify(() => marker.mark()).called(1);
    });

    test('an unreadable mark changes nothing', () async {
      when(() => marker.isMarked())
          .thenAnswer((_) async => const Err(UnknownFailure('io')));
      when(() => repository.currentUser).thenReturn(user);

      await signOutAfterReinstall();

      verifyNever(() => repository.signOut());
      verifyNever(() => marker.mark());
    });

    test('a failed sign-out leaves the mark for the next launch', () async {
      when(() => marker.isMarked()).thenAnswer((_) async => const Ok(false));
      when(() => repository.currentUser).thenReturn(user);
      when(() => repository.signOut())
          .thenAnswer((_) async => const Err(UnknownFailure('keychain')));

      await signOutAfterReinstall();

      verifyNever(() => marker.mark());
    });
  });

  group('WatchAuthUser', () {
    test('without signOutAfterReinstall, misses no early event', () async {
      final users = StreamController<AuthUser?>.broadcast();
      addTearDown(users.close);
      when(() => repository.watchUser()).thenAnswer((_) => users.stream);

      final seen = <AuthUser?>[];
      WatchAuthUser(repository)().listen(seen.add);
      users.add(user);
      await pumpEventQueue();

      expect(seen, [user]);
    });

    test('with signOutAfterReinstall, starts once that has run', () async {
      final signedOut = Completer<void>();
      when(() => marker.isMarked()).thenAnswer((_) async => const Ok(false));
      when(() => repository.currentUser).thenReturn(user);
      when(() => repository.signOut()).thenAnswer((_) async {
        await signedOut.future;
        return const Ok(null);
      });
      when(() => repository.watchUser()).thenAnswer((_) => Stream.value(null));

      final users = <AuthUser?>[];
      WatchAuthUser(
        repository,
        signOutAfterReinstall: signOutAfterReinstall,
      )().listen(users.add);
      await pumpEventQueue();
      verifyNever(() => repository.watchUser());

      signedOut.complete();
      await pumpEventQueue();
      expect(users, [null]);
    });
  });

  test('PreferencesInstallMarker keeps the mark', () async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    final marker = PreferencesInstallMarker(SharedPreferencesAsync());

    expect((await marker.isMarked()).valueOrNull, isFalse);
    await marker.mark();
    expect((await marker.isMarked()).valueOrNull, isTrue);
  });
}
