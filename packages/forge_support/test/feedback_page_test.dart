import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forge_core/forge_core.dart';
import 'package:forge_support/forge_support.dart';
import 'package:forge_ui/forge_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

class MockFeedbackCubit extends MockCubit<FeedbackState>
    implements FeedbackCubit {}

void main() {
  const editing = FeedbackState(draft: FeedbackDraft(source: 'rating'));
  late MockFeedbackCubit cubit;
  String? source;

  setUp(() {
    cubit = MockFeedbackCubit();
    when(() => cubit.send()).thenAnswer((_) async {});
    sl.registerFactoryParam<FeedbackCubit, String, void>((given, _) {
      source = given;
      return cubit;
    });
  });

  tearDown(() async {
    source = null;
    await sl.reset();
  });

  Future<void> pump(
    WidgetTester tester,
    Stream<FeedbackState> states, {
    FeedbackStrings strings = const FeedbackStrings(),
  }) async {
    whenListen(cubit, states, initialState: editing);
    await tester.pumpWidget(
      MaterialApp(
        theme: ForgeTheme.light(),
        home: Scaffold(
          body: Builder(
            builder: (context) => ForgeButton(
              label: 'Open',
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) =>
                      FeedbackPage(source: 'rating', strings: strings),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
  }

  testWidgets('opens the form for its source and sends on Send', (
    tester,
  ) async {
    await pump(
      tester,
      const Stream.empty(),
      strings: const FeedbackStrings(send: 'Go'),
    );

    expect(source, 'rating');
    await tester.tap(find.text('Go'));
    verify(() => cubit.send()).called(1);
  });

  testWidgets('types into the cubit', (tester) async {
    await pump(tester, const Stream.empty());

    await tester.enterText(find.byType(TextField).first, 'Hi');
    verify(() => cubit.setMessage('Hi')).called(1);
  });

  testWidgets('once sent, thanks and goes back', (tester) async {
    await pump(
      tester,
      Stream.value(editing.copyWith(status: FeedbackFormStatus.sent)),
    );
    await tester.pumpAndSettle();

    expect(find.byType(FeedbackPage), findsNothing);
    expect(find.text(const FeedbackStrings().sent), findsOneWidget);
  });

  testWidgets('a failed send says why and stays', (tester) async {
    await pump(
      tester,
      Stream.value(
        editing.copyWith(
          status: FeedbackFormStatus.failed,
          failure: const NetworkFailure(),
        ),
      ),
    );
    await tester.pump();

    expect(find.byType(FeedbackPage), findsOneWidget);
    expect(find.text(const FeedbackStrings().offline), findsOneWidget);
  });
}
