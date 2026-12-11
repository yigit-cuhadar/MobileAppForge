import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forge_admin/src/users/domain/admin_user.dart';
import 'package:forge_admin/src/users/domain/admin_user_repository.dart';
import 'package:forge_admin/src/users/domain/user_admin_usecases.dart';
import 'package:forge_admin/src/users/presentation/user_cubit.dart';
import 'package:forge_admin/src/users/presentation/user_page.dart';
import 'package:forge_admin/src/users/presentation/users_cubit.dart';
import 'package:forge_admin/src/users/presentation/users_page.dart';
import 'package:forge_admin/src/users/users_setup.dart';
import 'package:forge_auth/forge_auth.dart';
import 'package:forge_core/forge_core.dart';
import 'package:forge_ui/forge_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

class MockRepository extends Mock implements AdminUserRepository {}

class MockAuthRepository extends Mock implements AuthRepository {}

class NoActivity implements UserActivity {
  const NoActivity();

  @override
  String get columnLabel => 'Last seen';

  @override
  String columnValue(Map<Object?, Object?> data) => '';

  @override
  List<(String, String)> facts(Map<Object?, Object?> activity) => const [];

  @override
  String deletes(String who) => 'This deletes $who.';
}

final _signedUp = DateTime.utc(2026, 11, 2);

final _detail = UserDetail(
  uid: 'u1',
  email: 'u1@example.com',
  guest: false,
  providers: const ['password'],
  admin: false,
  signedUp: _signedUp,
  lastActive: null,
  server: null,
  activity: const {},
  devices: const [],
  revenueCat: null,
  revenueCatState: RevenueCatState.noCustomer,
);

final _row = UserRow(
  uid: 'u1',
  email: 'u1@example.com',
  guest: false,
  premium: false,
  signedUp: _signedUp,
  platform: null,
  data: const {},
);

void main() {
  late MockRepository repository;

  setUp(() {
    repository = MockRepository();
    when(() => repository.user('u1')).thenAnswer((_) async => Ok(_detail));
    when(() => repository.latest())
        .thenAnswer((_) async => Ok((users: [_row], next: null)));
    sl.registerFactoryParam<UserCubit, String, void>(
      (uid, _) => UserCubit(
        uid: uid,
        getAdminUser: GetAdminUser(repository),
        grantPremium: GrantPromotionalPremium(repository),
        revokePremium: RevokePromotionalPremium(repository),
        syncPremium: SyncPremiumFromRevenueCat(repository),
        sendPasswordReset: SendPasswordReset(MockAuthRepository()),
        setUserAdmin: SetUserAdmin(repository),
        deleteUserAccount: DeleteUserAccount(repository),
      ),
    );
  });

  tearDown(sl.reset);

  Future<void> pump(
    WidgetTester tester,
    Widget page, {
    Size size = const Size(1600, 1200),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(theme: ForgeTheme.light(), home: page));
    await tester.pumpAndSettle();
  }

  group('UserPage', () {
    // The Users section's list, which a user's page updates.
    Widget userPage({required bool premium}) => BlocProvider(
      create: (_) => UsersCubit(
        listLatestUsers: ListLatestUsers(repository),
        findUser: FindUser(repository),
      ),
      child: UserPage(
        uid: 'u1',
        activity: const NoActivity(),
        premium: premium,
      ),
    );

    testWidgets('with RevenueCat shows Premium and its actions', (
      tester,
    ) async {
      await pump(tester, userPage(premium: true));
      expect(find.text('Store subscription'), findsOneWidget);
      expect(find.text('Grant Premium'), findsOneWidget);
      expect(find.text('Revoke Premium'), findsOneWidget);
      expect(find.text('Sync from RevenueCat'), findsOneWidget);
      expect(find.text('Make admin'), findsOneWidget);
    });

    testWidgets('Sync from RevenueCat syncs, then reads the user again', (
      tester,
    ) async {
      when(() => repository.syncPremium('u1'))
          .thenAnswer((_) async => const Ok(null));
      await pump(tester, userPage(premium: true));
      await tester.tap(find.text('Sync from RevenueCat'));
      await tester.pumpAndSettle();
      verify(() => repository.syncPremium('u1')).called(1);
      verify(() => repository.user('u1')).called(2);
      expect(
        find.text('Server Premium synced from RevenueCat.'),
        findsOneWidget,
      );
    });

    testWidgets('without RevenueCat shows neither', (tester) async {
      await pump(tester, userPage(premium: false));
      expect(find.text('Premium'), findsNothing);
      expect(find.text('Store subscription'), findsNothing);
      expect(find.text('Grant Premium'), findsNothing);
      expect(find.text('Revoke Premium'), findsNothing);
      expect(find.text('Sync from RevenueCat'), findsNothing);
      expect(find.text('Account'), findsOneWidget);
      expect(find.text('Activity'), findsOneWidget);
      expect(find.text('Devices'), findsOneWidget);
      expect(find.text('Make admin'), findsOneWidget);
    });
  });

  group('UsersPage', () {
    Widget page({required bool premium}) => BlocProvider(
      create: (_) => UsersCubit(
        listLatestUsers: ListLatestUsers(repository),
        findUser: FindUser(repository),
      )..load(),
      child: UsersPage(activity: const NoActivity(), premium: premium),
    );

    testWidgets('has a Premium column with RevenueCat', (tester) async {
      await pump(tester, page(premium: true));
      expect(find.text('Premium'), findsOneWidget);
      expect(find.text('Free'), findsOneWidget);
    });

    // The sign-ups beside the panel's side menu in a narrow window, and in
    // a wide one.
    for (final (width, scrolls) in [(560.0, true), (1600.0, false)]) {
      testWidgets('at $width wide shows whole tags, scrolling: $scrolls', (
        tester,
      ) async {
        when(() => repository.latest()).thenAnswer(
          (_) async => Ok((
            users: [
              _row,
              UserRow(
                uid: 'g1',
                email: null,
                guest: true,
                premium: false,
                signedUp: _signedUp,
                platform: 'ios',
                data: const {},
              ),
              UserRow(
                uid: 'p1',
                email: 'p1@example.com',
                guest: false,
                premium: true,
                signedUp: _signedUp,
                platform: 'android',
                data: const {},
              ),
            ],
            next: null,
          )),
        );
        await pump(tester, page(premium: true), size: Size(width, 1200));
        for (final tag in ['Free', 'Guest', 'Premium']) {
          final text = find.descendant(
            of: find.byType(ForgeTag),
            matching: find.text(tag),
          );
          expect(
            tester.renderObject<RenderParagraph>(text).didExceedMaxLines,
            isFalse,
            reason: tag,
          );
        }
        final sideways = find.byWidgetPredicate(
          (w) =>
              w is SingleChildScrollView &&
              w.scrollDirection == Axis.horizontal,
        );
        expect(sideways, scrolls ? findsOneWidget : findsNothing);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('has none without RevenueCat', (tester) async {
      await pump(tester, page(premium: false));
      expect(find.text('Premium'), findsNothing);
      expect(find.text('Free'), findsNothing);
      expect(find.text('u1@example.com'), findsOneWidget);
    });
  });

  test('UsersSetup has Premium only with all three functions', () {
    const without = UsersSetup(
      functionsRegion: 'region',
      listFunction: 'list',
      findFunction: 'find',
      getFunction: 'get',
      setAdminFunction: 'setAdmin',
      deleteFunction: 'delete',
      activity: NoActivity(),
    );
    expect(without.premium, isFalse);
    expect(
      () => UsersSetup(
        functionsRegion: 'region',
        listFunction: 'list',
        findFunction: 'find',
        getFunction: 'get',
        grantPremiumFunction: 'grant',
        setAdminFunction: 'setAdmin',
        deleteFunction: 'delete',
        activity: const NoActivity(),
      ),
      throwsAssertionError,
    );
    expect(
      () => UsersSetup(
        functionsRegion: 'region',
        listFunction: 'list',
        findFunction: 'find',
        getFunction: 'get',
        grantPremiumFunction: 'grant',
        revokePremiumFunction: 'revoke',
        setAdminFunction: 'setAdmin',
        deleteFunction: 'delete',
        activity: const NoActivity(),
      ),
      throwsAssertionError,
    );
  });
}
