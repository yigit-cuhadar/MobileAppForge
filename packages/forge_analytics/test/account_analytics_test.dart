import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:forge_analytics/forge_analytics.dart';
import 'package:forge_auth/forge_auth.dart';
import 'package:mocktail/mocktail.dart';

import 'recording_telemetry.dart';

class MockAuthRepository extends Mock implements AuthRepository {}

void main() {
  late StreamController<AuthUser?> users;
  late RecordingTelemetry telemetry;
  late AccountAnalytics analytics;

  const guest = AuthUser(id: 'g1', isAnonymous: true);

  setUp(() {
    users = StreamController();
    telemetry = RecordingTelemetry();
    final auth = MockAuthRepository();
    when(() => auth.watchUser()).thenAnswer((_) => users.stream);
    analytics = AccountAnalytics(
      watchAuthUser: WatchAuthUser(auth),
      telemetry: telemetry,
    );
  });

  tearDown(() => analytics.cancel());

  Future<void> settle() => Future<void>.delayed(Duration.zero);

  test('the user at start is no sign-up or login', () async {
    users.add(const AuthUser(id: 'u1', signInMethods: {SignInMethod.google}));
    await settle();
    expect(telemetry.events, isEmpty);
    expect(telemetry.properties, {'account': 'google'});
  });

  test('a guest linking an account signs up with its method', () async {
    users
      ..add(guest)
      ..add(const AuthUser(id: 'g1', signInMethods: {SignInMethod.email}));
    await settle();
    expect(telemetry.events, [
      [
        'sign_up',
        {'method': 'email'},
      ],
    ]);
    expect(telemetry.properties['account'], 'email');
  });

  test('another account signed in to is a login', () async {
    users
      ..add(guest)
      ..add(const AuthUser(id: 'u2', signInMethods: {SignInMethod.apple}));
    await settle();
    expect(telemetry.events, [
      [
        'login',
        {'method': 'apple'},
      ],
    ]);
    expect(telemetry.properties['account'], 'apple');
  });

  test('the new account is followed before its login is logged', () async {
    users
      ..add(guest)
      ..add(const AuthUser(id: 'u2', signInMethods: {SignInMethod.apple}));
    await settle();
    expect(telemetry.calls, ['follow:${guest.id}', 'follow:u2', 'event:login']);
  });

  test('signing out to a new guest is neither', () async {
    users
      ..add(const AuthUser(id: 'u1', signInMethods: {SignInMethod.apple}))
      ..add(null)
      ..add(guest);
    await settle();
    expect(telemetry.events, isEmpty);
    expect(telemetry.properties['account'], 'guest');
  });

  test('the same user again changes nothing', () async {
    const user = AuthUser(id: 'u1', signInMethods: {SignInMethod.email});
    users
      ..add(user)
      ..add(
        const AuthUser(
          id: 'u1',
          signInMethods: {SignInMethod.email},
          emailVerified: true,
        ),
      );
    await settle();
    expect(telemetry.calls, ['follow:u1']);
  });

  group('signInMethodOf', () {
    test('is null for a guest', () {
      expect(signInMethodOf(guest), isNull);
    });

    test('names Apple, then Google, then email', () {
      AuthUser by(Set<SignInMethod> methods) =>
          AuthUser(id: 'u1', signInMethods: methods);

      expect(
        signInMethodOf(by(SignInMethod.values.toSet())),
        SignInMethod.apple,
      );
      expect(
        signInMethodOf(by({SignInMethod.email, SignInMethod.google})),
        SignInMethod.google,
      );
      expect(signInMethodOf(by({SignInMethod.email})), SignInMethod.email);
    });
  });
}
