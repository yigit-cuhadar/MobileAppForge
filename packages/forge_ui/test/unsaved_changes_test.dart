import 'package:flutter_test/flutter_test.dart';
import 'package:forge_ui/forge_ui.dart';
import 'package:material_ui/material_ui.dart';

class _Page implements UnsavedPage {
  _Page(this.location, {this.hasUnsavedChanges = true});

  @override
  final String location;

  @override
  bool hasUnsavedChanges;

  @override
  Future<bool> confirmDiscard() async => true;
}

UnsavedChanges _unsaved({Future<void> Function(BuildContext)? reveal}) =>
    UnsavedChanges(
      locationOf: (_) => '/a/edit',
      reveal: reveal ?? (_) async {},
    );

void main() {
  group('drops', () {
    final unsaved = _unsaved();

    test('going elsewhere in the same tab drops the page', () {
      expect(unsaved.drops('/a/item/1', '/a/new'), isTrue);
      expect(unsaved.drops('/a', '/a/item/1/edit'), isTrue);
    });

    test('going to the page or past it keeps it', () {
      expect(unsaved.drops('/a/new', '/a/new'), isFalse);
      expect(unsaved.drops('/a/item/1/edit', '/a/item/1'), isFalse);
    });

    test('a page whose path only starts the same is dropped', () {
      expect(unsaved.drops('/a/newx', '/a/new'), isTrue);
    });

    test('another tab keeps its own stack', () {
      expect(unsaved.drops('/b', '/a/new'), isFalse);
      expect(unsaved.drops('/ab', '/a/new'), isFalse);
    });
  });

  group('droppedBy', () {
    test('finds the page with changes that a location drops', () {
      final unsaved = _unsaved();
      final a = _Page('/a/new');
      final b = _Page('/b/new');
      unsaved
        ..add(a)
        ..add(b);

      expect(unsaved.droppedBy('/a/item/1'), a);
      expect(unsaved.droppedBy('/b'), b);
      expect(unsaved.droppedBy('/c'), isNull);
      expect(unsaved.droppedBy('/b/new'), isNull);
    });

    test('skips pages without changes', () {
      final unsaved = _unsaved();
      final page = _Page('/a/new', hasUnsavedChanges: false);
      unsaved.add(page);

      expect(unsaved.droppedBy('/a'), isNull);
      page.hasUnsavedChanges = true;
      expect(unsaved.droppedBy('/a'), page);
    });

    test('forgets a removed page', () {
      final unsaved = _unsaved();
      final page = _Page('/a/new');
      unsaved
        ..add(page)
        ..remove(page);

      expect(unsaved.droppedBy('/a'), isNull);
    });
  });

  group('UnsavedChangesGuard', () {
    late UnsavedChanges unsaved;
    late List<String> calls;
    late ValueNotifier<bool> dirty;
    late ValueNotifier<bool> shown;

    Future<void> pump(WidgetTester tester) async {
      calls = [];
      dirty = ValueNotifier(true);
      shown = ValueNotifier(true);
      unsaved = _unsaved(
        reveal: (_) async {
          calls.add('reveal');
        },
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: ForgeTheme.light(),
          home: UnsavedChangesScope(
            unsavedChanges: unsaved,
            child: ValueListenableBuilder(
              valueListenable: shown,
              builder: (context, shown, _) => shown
                  ? UnsavedChangesGuard(
                      hasChanges: () => dirty.value,
                      confirmDiscard: () async {
                        calls.add('prompt');
                        final discard = await showDialog<bool>(
                          context: context,
                          builder: (context) => AlertDialog(
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(context, false),
                                child: const Text('Keep'),
                              ),
                              TextButton(
                                onPressed: () => Navigator.pop(context, true),
                                child: const Text('Discard'),
                              ),
                            ],
                          ),
                        );
                        return discard ?? false;
                      },
                      child: Builder(
                        builder: (context) => TextButton(
                          onPressed: () => UnsavedChangesGuard.ask(context),
                          child: const Text('Back'),
                        ),
                      ),
                    )
                  : const SizedBox(),
            ),
          ),
        ),
      );
    }

    testWidgets('joins at its location while it has changes', (tester) async {
      await pump(tester);
      final page = unsaved.droppedBy('/a')!;
      expect(page.location, '/a/edit');
      dirty.value = false;
      expect(unsaved.droppedBy('/a'), isNull);
    });

    testWidgets('a navigation reveals the page, then asks; discarding '
        'leaves no changes', (tester) async {
      await pump(tester);
      final answer = unsaved.droppedBy('/a')!.confirmDiscard();
      await tester.pumpAndSettle();
      expect(calls, ['reveal', 'prompt']);
      await tester.tap(find.text('Discard'));
      await tester.pumpAndSettle();
      expect(await answer, isTrue);
      expect(unsaved.droppedBy('/a'), isNull);
    });

    testWidgets('keeping the changes keeps the page in', (tester) async {
      await pump(tester);
      final answer = unsaved.droppedBy('/a')!.confirmDiscard();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Keep'));
      await tester.pumpAndSettle();
      expect(await answer, isFalse);
      expect(unsaved.droppedBy('/a'), isNotNull);
    });

    testWidgets('asking while the prompt is open waits for it', (tester) async {
      await pump(tester);
      await tester.tap(find.text('Back'));
      await tester.pumpAndSettle();
      final answer = unsaved.droppedBy('/a')!.confirmDiscard();
      await tester.pumpAndSettle();
      expect(calls, ['prompt', 'reveal']);
      expect(find.text('Discard'), findsOneWidget);
      await tester.tap(find.text('Discard'));
      await tester.pumpAndSettle();
      expect(await answer, isTrue);
    });

    testWidgets('leaves once unmounted', (tester) async {
      await pump(tester);
      shown.value = false;
      await tester.pump();
      expect(unsaved.droppedBy('/a'), isNull);
    });
  });
}
