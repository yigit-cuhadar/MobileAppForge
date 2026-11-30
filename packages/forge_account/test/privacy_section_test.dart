import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forge_account/forge_account.dart';
import 'package:forge_core/forge_core.dart';
import 'package:forge_ui/forge_ui.dart';
import 'package:mocktail/mocktail.dart';

class MockConsentCubit extends MockCubit<ConsentState>
    implements ConsentCubit {}

void main() {
  late MockConsentCubit consent;
  late StreamController<ConsentState> states;
  late int policies;

  setUp(() {
    consent = MockConsentCubit();
    states = StreamController<ConsentState>.broadcast();
    policies = 0;
    when(() => consent.answer(any())).thenAnswer((_) async {});
  });

  tearDown(() => states.close());

  Future<void> pump(WidgetTester tester, ConsentState state) {
    whenListen(consent, states.stream, initialState: state);
    return tester.pumpWidget(
      MaterialApp(
        theme: ForgeTheme.light(),
        home: Scaffold(
          body: BlocProvider<ConsentCubit>.value(
            value: consent,
            child: PrivacySection(
              strings: const PrivacyStrings(),
              leading: [ListRow(title: '[LEADING]', onTap: () {})],
              onPolicy: () => policies++,
            ),
          ),
        ),
      ),
    );
  }

  ForgeSwitch shareSwitch(WidgetTester tester) =>
      tester.widget(find.byType(ForgeSwitch));

  testWidgets('the app rows come first, then the switch and the policy', (
    tester,
  ) async {
    await pump(tester, const ConsentState(collectUnanswered: true));
    final top = tester.getTopLeft(find.text('[LEADING]')).dy;
    expect(
      tester.getTopLeft(find.text('Share usage data')).dy,
      greaterThan(top),
    );
    await tester.tap(find.text('Privacy policy'));
    expect(policies, 1);
  });

  testWidgets('the switch waits for the answer to be read', (tester) async {
    await pump(tester, const ConsentState(collectUnanswered: true));
    expect(shareSwitch(tester).onChanged, isNull);
  });

  testWidgets('an unanswered user shares; turning it off answers no', (
    tester,
  ) async {
    await pump(
      tester,
      const ConsentState(
        collectUnanswered: true,
        uid: 'u1',
        stored: (consent: null, fromServer: true),
      ),
    );
    expect(shareSwitch(tester).value, isTrue);
    shareSwitch(tester).onChanged!(false);
    verify(() => consent.answer(false)).called(1);
  });

  testWidgets('opting in, an unanswered user does not share; turning it on '
      'answers yes', (tester) async {
    await pump(
      tester,
      const ConsentState(
        collectUnanswered: false,
        uid: 'u1',
        stored: (consent: null, fromServer: true),
      ),
    );
    expect(shareSwitch(tester).value, isFalse);
    shareSwitch(tester).onChanged!(true);
    verify(() => consent.answer(true)).called(1);
  });

  testWidgets('an answer not saved shows a snackbar', (tester) async {
    const loaded = ConsentState(
      collectUnanswered: true,
      uid: 'u1',
      stored: (consent: false, fromServer: true),
    );
    await pump(tester, loaded);
    states.add(
      const ConsentState(
        collectUnanswered: true,
        uid: 'u1',
        stored: (consent: false, fromServer: true),
        failure: NetworkFailure(),
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(find.text("Couldn't save your choice. Try again"), findsOneWidget);
  });
}
