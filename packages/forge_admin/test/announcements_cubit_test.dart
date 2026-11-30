import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:forge_core/forge_core.dart';
import 'package:forge_admin/src/access/domain/access_usecases.dart';
import 'package:forge_admin/src/announcements/domain/admin_announcement_repository.dart';
import 'package:forge_admin/src/announcements/domain/announcement.dart';
import 'package:forge_admin/src/announcements/domain/announcement_admin_usecases.dart';
import 'package:forge_admin/src/announcements/announcements_setup.dart';
import 'package:forge_admin/src/announcements/presentation/announcement_opens.dart';
import 'package:forge_admin/src/announcements/presentation/announcements_cubit.dart';
import 'package:mocktail/mocktail.dart';

class MockRepository extends Mock implements AdminAnnouncementRepository {}

class MockCheckAdminAccess extends Mock implements CheckAdminAccess {}

void main() {
  const languages = {'en', 'tr'};
  late MockRepository repository;
  late MockCheckAdminAccess checkAdminAccess;
  late StreamController<List<Announcement>> history;
  late AnnouncementsCubit cubit;

  const sent = SentAnnouncement(messageId: 'm1', alreadySent: false);
  final announcement = Announcement(
    id: 'r0',
    locale: 'en',
    title: 'Hello',
    body: 'World',
    status: AnnouncementStatus.sent,
    sentBy: 'admin1',
    requestedAt: DateTime(2026),
    sentAt: DateTime(2026),
  );

  // 10:30 on a known day, so scheduled times are fixed.
  final now = DateTime(2026, 11, 24, 10, 30);

  setUpAll(() {
    registerFallbackValue((
      id: 'x',
      draft: const AnnouncementDraft(locale: 'en'),
    ));
    registerFallbackValue(const AnnouncementDraft(locale: 'en'));
  });

  setUp(() async {
    repository = MockRepository();
    checkAdminAccess = MockCheckAdminAccess();
    history = StreamController();
    when(() => repository.watchHistory()).thenAnswer((_) => history.stream);
    when(() => repository.send(any())).thenAnswer((_) async => const Ok(sent));
    when(() => checkAdminAccess(true)).thenAnswer((_) async => const Ok(true));
    when(() => repository.sendTest(any())).thenAnswer(
      (_) async => const Ok(TestAnnouncementResult(delivered: 2, failed: 0)),
    );
    when(() => repository.cancel(any()))
        .thenAnswer((_) async => const Ok(null));
    // No retry fires during a test: [history] can be listened to only once.
    cubit = AnnouncementsCubit(
      watchAnnouncements: WatchAnnouncements(repository),
      sendAnnouncement: SendAnnouncement(repository, languages),
      sendTestAnnouncement: SendTestAnnouncement(repository, languages),
      cancelAnnouncement: CancelAnnouncement(repository),
      checkAdminAccess: checkAdminAccess,
      languages: languages,
      now: () => now,
      firstRetryDelay: const Duration(hours: 1),
    );
  });

  tearDown(() => cubit.close());

  void fill() => cubit
    ..setTitle(' New programs ')
    ..setBody('Three are live.');

  List<AnnouncementRequest> requests() => [
    for (final request in verify(() => repository.send(captureAny())).captured)
      request as AnnouncementRequest,
  ];

  test('shows the history, and keeps it when the stream fails', () async {
    expect(cubit.state.history, isNull);
    history.add([announcement]);
    await pumpEventQueue();
    expect(cubit.state.history, [announcement]);
    history.addError(const PermissionFailure());
    await pumpEventQueue();
    expect(cubit.state.historyFailure, isA<PermissionFailure>());
    expect(cubit.state.history, [announcement]);
  });

  test('cannot send until the draft passes', () async {
    expect(cubit.state.canSend, isFalse);
    await cubit.send();
    verifyNever(() => repository.send(any()));
    cubit.setTitle('Title');
    expect(cubit.state.canSend, isFalse);
    cubit.setBody('Body');
    expect(cubit.state.canSend, isTrue);
  });

  test('sends the trimmed draft, then empties the form', () async {
    fill();
    await cubit.send();
    final request = requests().single;
    expect(request.id, matches(RegExp(r'^[A-Za-z0-9]{20}$')));
    expect(
      request.draft,
      const AnnouncementDraft(
        locale: 'en',
        title: 'New programs',
        body: 'Three are live.',
      ),
    );
    final state = cubit.state;
    expect(state.status, AnnouncementSendStatus.sent);
    expect(state.sent, sent);
    expect(state.draft, const AnnouncementDraft(locale: 'en'));
    expect(state.lastAttempt, isNull);
    expect(state.formVersion, 1);
  });

  test('after a success, the same text again is a new request', () async {
    fill();
    await cubit.send();
    fill();
    await cubit.send();
    final ids = requests().map((r) => r.id).toList();
    expect(ids[1], isNot(ids[0]));
  });

  test('sends once while a send is underway, and locks the form', () async {
    final pending = Completer<Result<SentAnnouncement>>();
    when(() => repository.send(any())).thenAnswer((_) => pending.future);
    fill();
    final first = cubit.send();
    expect(cubit.state.status, AnnouncementSendStatus.sending);
    expect(cubit.state.canSend, isFalse);
    await cubit.send();
    cubit.setTitle('Changed');
    expect(cubit.state.draft.title, ' New programs ');
    pending.complete(const Ok(sent));
    await first;
    verify(() => repository.send(any())).called(1);
  });

  group('after a failure', () {
    setUp(() {
      when(() => repository.send(any()))
          .thenAnswer((_) async => const Err(NetworkFailure()));
      fill();
    });

    /// The ids of every request sent, the first failing one included.
    Future<List<String>> idsAfter(void Function() edit) async {
      await cubit.send();
      expect(cubit.state.status, AnnouncementSendStatus.failed);
      expect(cubit.state.failure, isA<NetworkFailure>());
      edit();
      await cubit.send();
      return [for (final request in requests()) request.id];
    }

    test('a retry keeps the request id', () async {
      final ids = await idsAfter(() {});
      expect(ids[1], ids[0]);
    });

    test('typing and deleting a character keeps the request id', () async {
      final ids = await idsAfter(
        () => cubit
          ..setBody('Three are live.!')
          ..setBody('Three are live.'),
      );
      expect(ids[1], ids[0]);
    });

    test('spaces around the text keep the request id', () async {
      final ids = await idsAfter(
        () => cubit
          ..setTitle('New programs')
          ..setBody('Three are live.  '),
      );
      expect(ids[1], ids[0]);
    });

    test('other text is a new request id', () async {
      final ids = await idsAfter(() => cubit.setBody('Four are live.'));
      expect(ids[1], isNot(ids[0]));
      expect(cubit.state.lastAttempt?.draft.body, 'Four are live.');
    });
  });

  test('a refusal for the claim refreshes the token and says so', () async {
    when(() => repository.send(any()))
        .thenAnswer((_) async => const Err(PermissionFailure()));
    fill();
    await cubit.send();
    verify(() => checkAdminAccess(true)).called(1);
    expect(cubit.state.failure, isA<PermissionFailure>());
    expect(cubit.state.accessRefreshed, isTrue);

    when(() => checkAdminAccess(true)).thenAnswer((_) async => const Ok(false));
    await cubit.send();
    expect(cubit.state.accessRefreshed, isFalse);
  });

  test("an edit keeps the last send's outcome until the next send", () async {
    fill();
    await cubit.send();
    cubit.setTitle('Next');
    expect(cubit.state.status, AnnouncementSendStatus.sent);
    expect(cubit.state.sent, sent);

    when(
      () => repository.send(any()),
    ).thenAnswer((_) async => const Err(AnnouncementOutcomeUnknownFailure()));
    cubit.setBody('Body');
    await cubit.send();
    cubit.setBody('Other body');
    expect(cubit.state.failure, isA<AnnouncementOutcomeUnknownFailure>());
    expect(cubit.state.sent, isNull);
  });

  group('audience and time', () {
    test('a scheduled draft starts on the next full hour an hour away and '
        'goes with its audience', () async {
      fill();
      cubit
        ..setAudience(AnnouncementAudience.premium)
        ..setScheduled(true);
      expect(cubit.state.draft.scheduleAt, DateTime(2026, 11, 24, 12));
      expect(cubit.state.canSend, isTrue);
      await cubit.send();
      final draft = requests().single.draft;
      expect(draft.audience, AnnouncementAudience.premium);
      expect(draft.scheduleAt, DateTime(2026, 11, 24, 12));
      // The next draft keeps the audience and goes now again.
      expect(cubit.state.draft.audience, AnnouncementAudience.premium);
      expect(cubit.state.draft.scheduleAt, isNull);
    });

    test('a time under a minute or over 30 days away cannot be sent', () async {
      fill();
      cubit.setScheduleAt(now.add(const Duration(seconds: 30)));
      expect(cubit.state.scheduleProblem, contains('a minute'));
      expect(cubit.state.canSend, isFalse);
      cubit.setScheduleAt(now.add(const Duration(days: 31)));
      expect(cubit.state.scheduleProblem, contains('30 days'));
      await cubit.send();
      verifyNever(() => repository.send(any()));
      cubit.setScheduled(false);
      expect(cubit.state.scheduleProblem, isNull);
      expect(cubit.state.canSend, isTrue);
    });
  });

  group('test send', () {
    test('goes to the admin and says how many devices took it', () async {
      fill();
      await cubit.sendTest();
      verify(() => repository.sendTest(any())).called(1);
      expect(cubit.state.testStatus, AnnouncementTestStatus.sent);
      expect(cubit.state.testResult?.delivered, 2);
      // A test is not the announcement: nothing was sent, the form stays.
      verifyNever(() => repository.send(any()));
      expect(cubit.state.draft.title, ' New programs ');
    });

    test('a send clears the last test\'s outcome', () async {
      fill();
      await cubit.sendTest();
      await cubit.send();
      expect(cubit.state.testStatus, AnnouncementTestStatus.idle);
      expect(cubit.state.testResult, isNull);
    });

    test('without a device it says so', () async {
      when(() => repository.sendTest(any()))
          .thenAnswer((_) async => const Err(NoTestDevicesFailure()));
      fill();
      await cubit.sendTest();
      expect(cubit.state.testStatus, AnnouncementTestStatus.failed);
      expect(cubit.state.testFailure, isA<NoTestDevicesFailure>());
    });

    test('needs a draft that passes', () async {
      await cubit.sendTest();
      verifyNever(() => repository.sendTest(any()));
    });
  });

  group('cancel', () {
    test('cancels by id and keeps no failure', () async {
      await cubit.cancel('r9');
      verify(() => repository.cancel('r9')).called(1);
      expect(cubit.state.cancelling, isEmpty);
      expect(cubit.state.cancelFailure, isNull);
    });

    test('a request no longer scheduled says why', () async {
      when(
        () => repository.cancel(any()),
      ).thenAnswer((_) async => const Err(AnnouncementNotCancellableFailure()));
      await cubit.cancel('r9');
      expect(
        cubit.state.cancelFailure,
        isA<AnnouncementNotCancellableFailure>(),
      );
    });
  });

  group('opens', () {
    Future<Result<List<AnnouncementItem>>> search(String query) async =>
        const Ok([]);
    final programs = const AnnouncementDestination('Programs', '/programs');
    final exercise = AnnouncementDestination.item(
      'An exercise',
      itemLabel: 'Exercise',
      search: search,
      path: (id) => '/exercises/$id',
    );
    const bench = AnnouncementItem(id: 'ex_bench', label: 'Bench Press');

    test('the default screen sends no link', () async {
      fill();
      expect(cubit.state.opens, const OpensDefault());
      await cubit.send();
      expect(requests().single.draft.link, isNull);
    });

    test('a destination sends its link, and a test carries it', () async {
      fill();
      cubit.setOpens(OpensDestination(programs));
      expect(cubit.state.draft.link, '/programs');
      await cubit.sendTest();
      final tested =
          verify(() => repository.sendTest(captureAny())).captured.single
              as AnnouncementDraft;
      expect(tested.link, '/programs');
      await cubit.send();
      expect(requests().single.draft.link, '/programs');
    });

    test('one that needs an item waits for it', () async {
      fill();
      cubit.setOpens(OpensDestination(exercise));
      expect(cubit.state.draft.link, isNull);
      expect(cubit.state.opens.problem, 'Pick the exercise');
      expect(cubit.state.canSend, isFalse);
      expect(cubit.state.canTest, isFalse);
      await cubit.send();
      verifyNever(() => repository.send(any()));

      cubit.setOpens(OpensDestination(exercise, item: bench));
      expect(cubit.state.draft.link, '/exercises/ex_bench');
      expect(cubit.state.canSend, isTrue);
    });

    test('a custom path is sent trimmed, and only a path in the app', () {
      fill();
      cubit.setOpens(const OpensPath());
      expect(cubit.state.canSend, isFalse);
      cubit.setOpens(const OpensPath('https://evil.com'));
      expect(cubit.state.opens.problem, isNotNull);
      expect(cubit.state.canSend, isFalse);
      cubit.setOpens(const OpensPath(' /progress/body '));
      expect(cubit.state.draft.link, '/progress/body');
      expect(cubit.state.canSend, isTrue);
    });

    test('another link is another request', () async {
      when(() => repository.send(any()))
          .thenAnswer((_) async => const Err(NetworkFailure()));
      fill();
      await cubit.send();
      cubit.setOpens(OpensDestination(programs));
      await cubit.send();
      final [first, second] = requests();
      expect(second.id, isNot(first.id));
    });

    test('after a send the form opens the default screen again', () async {
      fill();
      cubit.setOpens(OpensDestination(programs));
      await cubit.send();
      expect(cubit.state.opens, const OpensDefault());
      expect(cubit.state.draft.link, isNull);
    });
  });
}
