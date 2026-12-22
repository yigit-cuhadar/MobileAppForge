import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forge_account/forge_account.dart';
import 'package:forge_auth/forge_auth.dart';
import 'package:forge_core/forge_core.dart';
import 'package:forge_ui/forge_ui.dart';
import 'package:mocktail/mocktail.dart';

class MockAuthCubit extends MockCubit<AuthState> implements AuthCubit {}

class MockDeleteAccountCubit extends MockCubit<DeleteAccountState>
    implements DeleteAccountCubit {}

void main() {
  const member = AuthUser(
    id: 'u1',
    email: 'a@b.co',
    signInMethods: {SignInMethod.email},
  );
  const guest = AuthUser(id: 'g1', isAnonymous: true);

  late MockDeleteAccountCubit delete;
  late StreamController<DeleteAccountState> states;

  setUpAll(() => registerFallbackValue(SocialProvider.google));

  setUp(() {
    delete = MockDeleteAccountCubit();
    states = StreamController<DeleteAccountState>.broadcast();
    whenListen(
      delete,
      states.stream,
      initialState: const DeleteAccountState(DeleteStatus.idle),
    );
    when(() => delete.delete()).thenAnswer((_) async {});
    when(() => delete.deleteWithApple()).thenAnswer((_) async {});
    when(() => delete.confirmPassword(any())).thenAnswer((_) async {});
    when(() => delete.confirmWithProvider(any())).thenAnswer((_) async {});
    sl.registerFactory<DeleteAccountCubit>(() => delete);
  });

  tearDown(() async {
    await states.close();
    await sl.reset();
  });

  Future<void> pump(WidgetTester tester, AuthUser user) {
    tester.view
      ..physicalSize = const Size(400, 1200)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final auth = MockAuthCubit();
    when(() => auth.state).thenReturn(Authenticated(user));
    when(() => auth.user).thenReturn(user);
    return tester.pumpWidget(
      MaterialApp(
        theme: ForgeTheme.light(),
        home: BlocProvider<AuthCubit>.value(
          value: auth,
          child: DeleteAccountPage(
            strings: DeleteAccountStrings(
              removes: (email) => ['[DATA]', if (email != null) '[$email]'],
              notes: const ['[NOTE]'],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> emit(WidgetTester tester, DeleteAccountState state) async {
    when(() => delete.state).thenReturn(state);
    states.add(state);
    await tester.pump();
    await tester.pump();
  }

  testWidgets("lists the app's items, the account's sign-in included", (
    tester,
  ) async {
    await pump(tester, member);
    expect(find.text('[DATA]'), findsOneWidget);
    expect(find.text('[a@b.co]'), findsOneWidget);
    expect(find.text('[NOTE]'), findsOneWidget);
    expect(find.text('Delete account'), findsNWidgets(2));
  });

  testWidgets('a guest deletes their data', (tester) async {
    await pump(tester, guest);
    expect(find.text('Delete my data'), findsNWidgets(2));
    expect(find.text('[DATA]'), findsOneWidget);
    expect(find.textContaining('['), findsNWidgets(2));
  });

  testWidgets('deletes only once confirmed', (tester) async {
    await pump(tester, member);
    await tester.tap(find.widgetWithText(ForgeButton, 'Delete account'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ForgeButton, 'Cancel'));
    await tester.pumpAndSettle();
    verifyNever(() => delete.delete());
    await tester.tap(find.widgetWithText(ForgeButton, 'Delete account'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ForgeButton, 'Delete'));
    await tester.pumpAndSettle();
    verify(() => delete.delete()).called(1);
  });

  testWidgets('a recent sign-in asks for the password, then deletes', (
    tester,
  ) async {
    await pump(tester, member);
    await emit(tester, const DeleteAccountState(DeleteStatus.needsSignIn));
    await tester.pumpAndSettle();
    expect(find.text("Confirm it's you"), findsOneWidget);
    await tester.enterText(find.byType(EditableText), 'secret');
    await tester.tap(find.widgetWithText(ForgeButton, 'Delete'));
    await tester.pumpAndSettle();
    verify(() => delete.confirmPassword('secret')).called(1);
  });

  for (final (begun, others) in [
    (null, true),
    (DeleteStatus.partlyDeleted, true),
    (DeleteStatus.unknown, false),
  ]) {
    testWidgets('with Apple linked and $begun, the sign-in asked for '
        '${others ? 'may be any' : "is Apple's alone"}', (tester) async {
      await pump(
        tester,
        const AuthUser(
          id: 'u1',
          email: 'a@b.co',
          signInMethods: {
            SignInMethod.email,
            SignInMethod.google,
            SignInMethod.apple,
          },
        ),
      );
      await emit(
        tester,
        DeleteAccountState(DeleteStatus.needsSignIn, begun: begun),
      );
      await tester.pumpAndSettle();
      final count = others ? findsOneWidget : findsNothing;
      expect(find.byType(EditableText), count);
      expect(find.text('Continue with Google'), count);
      await tester.tap(find.text('Continue with Apple'));
      await tester.pumpAndSettle();
      verify(() => delete.confirmWithProvider(SocialProvider.apple)).called(1);
    });
  }

  testWidgets('while nobody can tell, a user without Apple signs in as '
      'before', (tester) async {
    await pump(
      tester,
      const AuthUser(
        id: 'u1',
        email: 'a@b.co',
        signInMethods: {SignInMethod.email, SignInMethod.google},
      ),
    );
    await emit(
      tester,
      const DeleteAccountState(
        DeleteStatus.needsSignIn,
        begun: DeleteStatus.unknown,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(EditableText), findsOneWidget);
    expect(find.text('Continue with Google'), findsOneWidget);
  });

  testWidgets('a failure is named', (tester) async {
    await pump(tester, member);
    await emit(
      tester,
      const DeleteAccountState(
        DeleteStatus.failed,
        failure: DeletionUnavailableFailure(),
      ),
    );
    expect(
      find.text(
        "Deleting accounts isn't available yet, so nothing was deleted.",
      ),
      findsOneWidget,
    );
  });

  /// Whether the page can be left, by its back button and the system's.
  (bool, bool) leaves(WidgetTester tester) => (
    tester.widget<ForgeAppBar>(find.byType(ForgeAppBar)).back,
    tester
        .widget<PopScope>(find.byWidgetPredicate((w) => w is PopScope))
        .canPop,
  );

  for (final (begun, title) in [
    (
      DeleteStatus.partlyDeleted,
      'Almost done: your data is deleted, but your sign-in is not yet. '
          'Try again to finish.',
    ),
    (
      DeleteStatus.unknown,
      "The connection was lost, so we can't tell whether your account is "
          'deleted. Connect to the internet and try again.',
    ),
  ]) {
    testWidgets('$begun: only trying again is offered, and the page stays '
        'while it does', (tester) async {
      await pump(tester, member);
      expect(leaves(tester), (true, true));
      for (final status in [begun, DeleteStatus.deleting, begun]) {
        await emit(tester, DeleteAccountState(status, begun: begun));
        expect(find.text(title), findsOneWidget);
        expect(leaves(tester), (false, false));
        final button = tester.widget<ForgeButton>(
          find.widgetWithText(ForgeButton, 'Delete account'),
        );
        expect(button.onPressed, isNull);
        expect(button.loading, isFalse);
      }
      await tester.tap(find.widgetWithText(ForgeButton, 'Try again'));
      verify(() => delete.delete()).called(1);
    });
  }

  testWidgets('on a screen shorter than the page, the card comes into view '
      'when it appears and when it changes', (tester) async {
    await pump(tester, member);
    tester.view.physicalSize = const Size(320, 340);
    await tester.pumpAndSettle();
    final button = find.widgetWithText(ForgeButton, 'Delete account');
    final retry = find.widgetWithText(ForgeButton, 'Try again');
    for (final begun in [DeleteStatus.unknown, DeleteStatus.partlyDeleted]) {
      await tester.scrollUntilVisible(
        button,
        100,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(retry.hitTestable(), findsNothing);
      await emit(tester, DeleteAccountState(begun, begun: begun));
      await tester.pumpAndSettle();
      expect(retry.hitTestable(), findsOneWidget);
      expect(
        tester.getTopLeft(find.byType(SectionCard)).dy,
        greaterThanOrEqualTo(tester.getBottomLeft(find.byType(ForgeAppBar)).dy),
      );
    }
  });

  testWidgets('a deletion cannot be left while it runs', (tester) async {
    await pump(tester, member);
    await emit(tester, const DeleteAccountState(DeleteStatus.deleting));
    expect(leaves(tester), (false, false));
    await emit(tester, const DeleteAccountState(DeleteStatus.idle));
    expect(leaves(tester), (true, true));
  });

  testWidgets('finishing without a connection says why it did not', (
    tester,
  ) async {
    const reason =
        "Couldn't finish. Check your internet connection and try again.";
    await pump(tester, member);
    await emit(
      tester,
      const DeleteAccountState(
        DeleteStatus.partlyDeleted,
        failure: PartlyDeletedFailure(),
        begun: DeleteStatus.partlyDeleted,
      ),
    );
    expect(find.text(reason), findsNothing);
    for (final cause in const [NetworkFailure(), DeletionUnknownFailure()]) {
      await emit(
        tester,
        DeleteAccountState(
          DeleteStatus.partlyDeleted,
          failure: PartlyDeletedFailure('offline', cause),
          begun: DeleteStatus.partlyDeleted,
        ),
      );
      expect(find.text(reason), findsOneWidget);
      await tester.pumpAndSettle(const Duration(seconds: 5));
    }
    // Nor does the sign-in it asks for claim that nothing was deleted.
    await emit(
      tester,
      const DeleteAccountState(
        DeleteStatus.needsSignIn,
        failure: NetworkFailure(),
        begun: DeleteStatus.partlyDeleted,
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(ForgeDialog),
        matching: find.text(reason),
      ),
      findsOneWidget,
    );
  });
}
