/// Ready-made account feature: account deletion through a callable Cloud
/// Function, the signed-in user's analytics consent, and whether this
/// device's writes are on the server.
///
/// `AccountModule.collectUnanswered` is the value the app gives
/// `initFirebase`, so the consent switch shows what applies to a user who
/// never answered. It is required: an app upgrading from a forge tag
/// without it passes its own value (opt-out apps `true`). That `Telemetry`
/// is registered by the app itself (`sl.registerSingleton<Telemetry>`),
/// no longer passed to `AccountModule`.
library;

export 'src/account_module.dart';
export 'src/data/firestore_consent_repository.dart';
export 'src/domain/account_repository.dart';
export 'src/domain/account_usecases.dart';
export 'src/domain/consent_repository.dart';
export 'src/domain/sync_repository.dart';
export 'src/presentation/consent_cubit.dart';
export 'src/presentation/delete_account_cubit.dart';
export 'src/presentation/delete_account_page.dart';
export 'src/presentation/account_strings.dart';
export 'src/presentation/privacy_section.dart';
export 'src/presentation/sync_status_cubit.dart';
