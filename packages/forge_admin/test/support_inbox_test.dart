import 'package:flutter_test/flutter_test.dart';
import 'package:forge_admin/forge_admin.dart';
import 'package:forge_admin/src/support/presentation/support_format.dart';
import 'package:forge_admin/src/support/presentation/support_inbox_page.dart';
import 'package:forge_core/forge_core.dart';
import 'package:forge_support/forge_support.dart';
import 'package:forge_ui/forge_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

class MockRepository extends Mock implements SupportInboxRepository {}

const _setup = SupportInboxSetup(
  functionsRegion: 'region',
  feedback: 'feedback',
  replyFunction: 'replyToUser',
  replyFrom: 'help@example.com',
  replySubject: 'Re: Your message',
  subtitle: 'Messages from the feedback form',
);

const _thread = SupportThread(
  path: 'users/u1/feedback/a',
  uid: 'u1',
  email: 'p@example.com',
  message: 'Hi there',
  source: 'profile',
  appVersion: '1.0.0+12',
  platform: 'ios',
  osVersion: '18.1',
  deviceModel: 'iPhone 15',
  locale: 'en-GB',
  createdAt: null,
  status: ThreadStatus.unreplied,
  lastReplyAt: null,
);

const _noEmail = SupportThread(
  path: 'users/u2/feedback/b',
  uid: 'u2',
  email: null,
  message: 'No address',
  source: '',
  appVersion: '',
  platform: '',
  osVersion: '',
  deviceModel: '',
  locale: '',
  createdAt: null,
  status: ThreadStatus.unreplied,
  lastReplyAt: null,
);

final _reply = SupportReply(
  id: 'r1',
  message: 'Thanks!',
  to: 'p@example.com',
  status: ReplyStatus.sent,
  sentByEmail: 'admin@example.com',
  requestedAt: DateTime.utc(2026, 11, 20),
  sentAt: DateTime.utc(2026, 11, 20),
);

void main() {
  late MockRepository repository;

  setUpAll(
    () => registerFallbackValue((
      id: '',
      threadPath: '',
      message: '',
      close: false,
    )),
  );

  setUp(() {
    repository = MockRepository();
    when(() => repository.watchThreads(ThreadFilter.open))
        .thenAnswer((_) => Stream.value([_thread, _noEmail]));
    when(() => repository.watchThreads(ThreadFilter.closed))
        .thenAnswer((_) => Stream.value(const []));
    when(() => repository.watchReplies(any()))
        .thenAnswer((_) => Stream.value([_reply]));
    const SupportInboxAdminModule(_setup).register(sl);
    // The module's repository is Firestore's; the tests answer instead.
    sl
      ..unregister<SupportInboxRepository>()
      ..registerSingleton<SupportInboxRepository>(repository);
  });

  tearDown(sl.reset);

  Future<void> pumpPage(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1600, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(theme: ForgeTheme.light(), home: const SupportInboxPage()),
    );
    await tester.pumpAndSettle();
  }

  group('SupportInboxPage', () {
    testWidgets('lists the threads under the app\'s subtitle', (tester) async {
      await pumpPage(tester);
      expect(find.text('Messages from the feedback form'), findsOneWidget);
      expect(find.text('p@example.com'), findsOneWidget);
      expect(find.text('No reply email'), findsOneWidget);
      expect(find.text('Pick a thread to read it and reply.'), findsOneWidget);
    });

    testWidgets('opens a thread with its replies from the app\'s address', (
      tester,
    ) async {
      await pumpPage(tester);
      await tester.tap(find.text('Hi there'));
      await tester.pumpAndSettle();
      expect(find.text('Reply from help@example.com'), findsOneWidget);
      expect(find.text('Thanks!'), findsOneWidget);
      expect(
        find.text(
          'Reply by email to p@example.com from help@example.com · '
          'subject “Re: Your message”',
        ),
        findsOneWidget,
      );
    });

    testWidgets('sends the reply, naming the app\'s function when it is '
        'missing', (tester) async {
      when(() => repository.sendReply(any()))
          .thenAnswer((_) async => const Err(RepliesUnavailableFailure()));
      await pumpPage(tester);
      await tester.tap(find.text('Hi there'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Hello back');
      await tester.pump();
      await tester.tap(find.text('Send reply'));
      await tester.pumpAndSettle();

      final request =
          verify(() => repository.sendReply(captureAny())).captured.single
              as ReplyRequest;
      expect(request.threadPath, _thread.path);
      expect(request.message, 'Hello back');
      expect(request.close, isFalse);
      expect(
        find.text(
          'Replies cannot be sent: the replyToUser function is not '
          'deployed to this project.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('offers no reply box for a sender without email', (
      tester,
    ) async {
      await pumpPage(tester);
      await tester.tap(find.text('No address'));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsNothing);
      expect(find.textContaining('reply cannot be sent'), findsOneWidget);
      expect(find.text('Close'), findsOneWidget);
    });
  });

  group('supportInboxSection', () {
    test('opens the inbox under its group', () {
      final section = supportInboxSection(group: 'People');
      expect(section.group, 'People');
      expect(section.label, 'Support inbox');
      expect(section.path, '/support');
    });

    Future<void> pumpCount(WidgetTester tester, int count) async {
      when(() => repository.watchNewCount())
          .thenAnswer((_) => Stream.value(count));
      await tester.pumpWidget(
        MaterialApp(
          theme: ForgeTheme.light(),
          home: Scaffold(body: supportInboxSection().count!),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('counts New threads', (tester) async {
      await pumpCount(tester, 3);
      expect(find.text('3'), findsOneWidget);
    });

    testWidgets('shows the cap with a plus from it on', (tester) async {
      await pumpCount(tester, newCountCap);
      expect(find.text('$newCountCap+'), findsOneWidget);
    });

    testWidgets('shows no count without New threads', (tester) async {
      await pumpCount(tester, 0);
      expect(find.byType(ForgeTag), findsNothing);
    });
  });

  group('format', () {
    final now = DateTime(2026, 11, 21, 12);

    test('a thread\'s time in its row', () {
      expect(threadTimeLabel(null, now), 'Pending');
      expect(
        threadTimeLabel(DateTime(2026, 11, 21, 11, 59, 30), now),
        'Just now',
      );
      expect(threadTimeLabel(DateTime(2026, 11, 21, 11, 15), now), '45m ago');
      expect(threadTimeLabel(DateTime(2026, 11, 21, 9, 30), now), '2h ago');
      expect(threadTimeLabel(DateTime(2026, 11, 20, 18), now), 'Yesterday');
      expect(threadTimeLabel(DateTime(2026, 11, 18), now), 'Nov 18');
      expect(threadTimeLabel(DateTime(2025, 11, 18), now), 'Nov 18, 2025');
    });

    test('what the app sent along', () {
      expect(
        threadDetailsLabel(_thread),
        'From Profile · App 1.0.0 (12) · iOS 18.1 · iPhone 15 · en-GB · user ',
      );
    });

    test('a failure names the app\'s reply function', () {
      expect(
        supportFailureMessage(
          const RepliesUnavailableFailure(),
          replyFunction: 'replyToUser',
        ),
        'Replies cannot be sent: the replyToUser function is not deployed '
        'to this project.',
      );
      expect(
        supportFailureMessage(
          const NotFoundFailure(),
          replyFunction: 'replyToUser',
        ),
        'This thread no longer exists.',
      );
    });
  });
}
