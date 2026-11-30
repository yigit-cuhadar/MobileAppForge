import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forge_admin/src/access/domain/access_usecases.dart';
import 'package:forge_admin/src/announcements/announcements_setup.dart';
import 'package:forge_admin/src/announcements/domain/admin_announcement_repository.dart';
import 'package:forge_admin/src/announcements/domain/announcement_admin_usecases.dart';
import 'package:forge_admin/src/announcements/presentation/announcement_opens.dart';
import 'package:forge_admin/src/announcements/presentation/announcements_cubit.dart';
import 'package:forge_admin/src/announcements/presentation/item_search_cubit.dart';
import 'package:forge_admin/src/announcements/presentation/opens_fields.dart';
import 'package:forge_admin/src/shell/admin_text.dart';
import 'package:forge_core/forge_core.dart';
import 'package:forge_ui/forge_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

class MockRepository extends Mock implements AdminAnnouncementRepository {}

class MockCheckAdminAccess extends Mock implements CheckAdminAccess {}

void main() {
  const bench = AnnouncementItem(id: 'ex_bench', label: 'Bench Press');
  final queries = <String>[];
  final exercise = AnnouncementDestination.item(
    'An exercise',
    itemLabel: 'Exercise',
    search: (query) async {
      queries.add(query);
      return const Ok([bench]);
    },
    path: (id) => '/exercises/$id',
  );
  final setup = AnnouncementsSetup(
    functionsRegion: 'r',
    sendFunction: 's',
    cancelFunction: 'c',
    languages: const {'en'},
    opens: 'Today',
    destinations: [
      const AnnouncementDestination('Programs', '/programs'),
      exercise,
    ],
  );
  late AnnouncementsCubit cubit;

  setUp(() {
    queries.clear();
    final repository = MockRepository();
    when(() => repository.watchHistory())
        .thenAnswer((_) => const Stream.empty());
    cubit = AnnouncementsCubit(
      watchAnnouncements: WatchAnnouncements(repository),
      sendAnnouncement: SendAnnouncement(repository, setup.languages),
      sendTestAnnouncement: SendTestAnnouncement(repository, setup.languages),
      cancelAnnouncement: CancelAnnouncement(repository),
      checkAdminAccess: MockCheckAdminAccess(),
      languages: setup.languages,
    );
  });

  tearDown(() => cubit.close());

  Future<void> pump(WidgetTester tester) => tester.pumpWidget(
    MaterialApp(
      theme: ForgeTheme.light(),
      home: Scaffold(
        body: BlocProvider.value(value: cubit, child: OpensFields(setup)),
      ),
    ),
  );

  Future<void> choose(WidgetTester tester, String label) async {
    await tester.tap(find.byType(DropdownButtonFormField<int>));
    await tester.pumpAndSettle();
    await tester.tap(find.text(label).last);
    await tester.pumpAndSettle();
  }

  testWidgets('starts on the default screen, sending no link', (tester) async {
    await pump(tester);
    expect(find.text('Today'), findsOneWidget);
    expect(
      find.text('Sends no link: every app version opens Today.'),
      findsOneWidget,
    );
  });

  testWidgets('a fixed screen needs no second field', (tester) async {
    await pump(tester);
    await choose(tester, 'Programs');
    expect(cubit.state.opens, OpensDestination(setup.destinations.first));
    expect(cubit.state.draft.link, '/programs');
    expect(find.byType(TextFormField), findsNothing);
  });

  testWidgets('an item is searched for and picked', (tester) async {
    await pump(tester);
    await choose(tester, 'An exercise');
    expect(find.text('Pick the exercise'), findsOneWidget);

    await tester.tap(
      find.ancestor(of: find.text('Exercise'), matching: find.byType(InkWell)),
    );
    await tester.pumpAndSettle();
    expect(queries, ['']);
    await tester.tap(find.text('Bench Press'));
    await tester.pumpAndSettle();

    expect(cubit.state.opens, OpensDestination(exercise, item: bench));
    expect(cubit.state.draft.link, '/exercises/ex_bench');
    expect(find.text('Bench Press'), findsOneWidget);
  });

  testWidgets('a custom path is typed', (tester) async {
    await pump(tester);
    await choose(tester, 'Custom path…');
    await tester.enterText(find.byType(TextFormField), '/progress/body');
    await tester.pump();
    expect(cubit.state.draft.link, '/progress/body');
    expect(cubit.state.opens.problem, isNull);
  });

  testWidgets('a first search that fails shows why, not a spinner', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ForgeTheme.light(),
        home: BlocProvider(
          create: (_) =>
              ItemSearchCubit((_) async => const Err(NetworkFailure())),
          child: const ItemSearchDialog(title: 'Exercise'),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(find.byType(LoadingView), findsNothing);
    expect(
      find.text(adminFailureMessage(const NetworkFailure())),
      findsOneWidget,
    );
  });

  testWidgets('the path field hints a path of the app', (tester) async {
    await pump(tester);
    await choose(tester, 'Custom path…');
    expect(find.text('/programs'), findsOneWidget);
  });
}
