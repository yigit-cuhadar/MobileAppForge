import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forge_ui/forge_ui.dart';
import 'package:forge_admin/src/announcements/domain/announcement.dart';
import 'package:forge_admin/src/announcements/presentation/send_confirm_dialog.dart';

void main() {
  const draft = AnnouncementDraft(
    locale: 'en',
    title: 'New programs',
    body: 'Three.',
  );

  /// Opens the dialog; [answer] gets what it pops.
  Future<void> open(
    WidgetTester tester,
    List<bool?> answer, {
    AnnouncementDraft draft = draft,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ForgeTheme.light(),
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => answer.add(
              await showDialog<bool>(
                context: context,
                builder: (_) => SendConfirmDialog(draft: draft, opens: 'Today'),
              ),
            ),
            child: const Text('Open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
  }

  testWidgets('shows the text and sends only once the box is ticked', (
    tester,
  ) async {
    final answer = <bool?>[];
    await open(tester, answer);
    expect(find.text('Send to every user now?'), findsOneWidget);
    expect(find.text('New programs'), findsOneWidget);
    expect(find.text('Three.'), findsOneWidget);
    expect(find.text('Tapping it opens Today.'), findsOneWidget);

    await tester.tap(find.text('Send now'));
    await tester.pumpAndSettle();
    expect(answer, isEmpty);

    await tester.tap(find.text('I understand it cannot be recalled'));
    await tester.pump();
    await tester.tap(find.text('Send now'));
    await tester.pumpAndSettle();
    expect(answer, [true]);
  });

  testWidgets('Cancel sends nothing', (tester) async {
    final answer = <bool?>[];
    await open(tester, answer);
    await tester.tap(find.byType(ForgeCheckbox));
    await tester.pump();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(answer, [false]);
  });

  testWidgets('a scheduled one names its audience and time and needs no tick', (
    tester,
  ) async {
    final answer = <bool?>[];
    final at = DateTime(2026, 11, 25, 9);
    await open(
      tester,
      answer,
      draft: AnnouncementDraft(
        locale: 'en',
        title: 'New programs',
        body: 'Three.',
        audience: AnnouncementAudience.premium,
        scheduleAt: at,
      ),
    );
    expect(
      find.textContaining('Send to Premium users on Wed, Nov 25 at 09:00'),
      findsOneWidget,
    );
    expect(find.text('I understand it cannot be recalled'), findsNothing);
    await tester.tap(find.text('Schedule'));
    await tester.pumpAndSettle();
    expect(answer, [true]);
  });

  testWidgets('names where a link opens, with its path', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ForgeTheme.light(),
        home: SendConfirmDialog(
          draft: draft.copyWith(link: () => '/exercises/ex_bench'),
          opens: 'Exercise: Bench Press',
        ),
      ),
    );
    expect(
      find.text(
        'Tapping it opens Exercise: Bench Press (/exercises/ex_bench).',
      ),
      findsOneWidget,
    );
  });
}
