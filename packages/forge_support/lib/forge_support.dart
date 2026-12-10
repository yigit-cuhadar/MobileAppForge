/// User feedback and the support inbox that answers it.
///
/// The app registers `FeedbackFormModule` and opens `FeedbackPage` with
/// `FeedbackStrings` of its own; messages go to each user's feedback
/// collection with forge_device's `DeviceDetailsSource` details. An admin
/// panel registers `SupportInboxModule` and builds an inbox page over the
/// cubits; forge_admin's Support inbox section is one. Replies go through a callable the app deploys: it takes
/// `requestId`, `threadPath`, `message` and `close`, keeps each reply in
/// `{thread}/replies/{requestId}` and refuses with a `details.reason`
/// (see `FirestoreSupportInboxRepository`).
library;

export 'src/domain/feedback.dart';
export 'src/domain/feedback_repository.dart';
export 'src/domain/feedback_usecases.dart';
export 'src/domain/support_inbox_repository.dart';
export 'src/domain/support_inbox_usecases.dart';
export 'src/domain/support_thread.dart';
export 'src/feedback_form_module.dart';
export 'src/presentation/feedback_cubit.dart';
export 'src/presentation/feedback_page.dart';
export 'src/presentation/feedback_strings.dart';
export 'src/presentation/new_thread_count_cubit.dart';
export 'src/presentation/support_inbox_cubit.dart';
export 'src/presentation/support_thread_cubit.dart';
export 'src/support_inbox_module.dart';
