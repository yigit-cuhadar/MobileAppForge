/// A Flutter-web admin panel for an app's Firebase project: email sign-in,
/// a gate that admits only users with the admin claim, a left menu of
/// sections, and ready sections for the dashboard, announcements, users,
/// the support inbox and app settings.
///
/// ## Wiring
///
/// The app's web entry point initialises Firebase, registers forge_auth's
/// `AuthModule`, [AdminAccessModule] and the module of each section it
/// shows, and runs [AdminApp] with its `AppEnv`, the Firebase `projectId`
/// (named in a banner above every page, in the error colours on prod) and
/// an [AdminPanel]: the app's name, what grants the claim (`grantedBy`, as
/// the access page names it), the `home` path and the menu's
/// [AdminSection]s in order. The dashboard also needs `AppEnv` in `sl`.
///
/// Each section module takes its setup and registers it in `sl`, with its
/// repository, use cases and cubits:
///
/// - [DashboardAdminModule] with [DashboardSetup], for [DashboardPage].
///   With RevenueCat the setup names the billing function, and the page
///   lists the latest refunds and billing issues.
/// - [AnnouncementAdminModule] with [AnnouncementsSetup], for
///   [AnnouncementsPage].
/// - [UserAdminModule] with [UsersSetup]; [usersSection] is the whole
///   section, the list and a user's page. Without RevenueCat the setup
///   leaves out the three Premium functions, and the pages show no
///   Premium.
/// - [SupportInboxAdminModule] with [SupportInboxSetup];
///   [supportInboxSection] is the whole section, with the menu's count of
///   New threads.
/// - [AppSettingsAdminModule] with [AppSettingsSetup], for
///   [AppSettingsPage].
///
/// For the other pages the app builds the [AdminSection] itself, with a
/// route to the page. Its own sections use the shell's parts:
/// [PageHeader], [FormSection], [FilterColumn], [SortHeader],
/// [ProblemCard], [PublishBar], [PageWithHistory] and [UnloadGuard].
///
/// ## Access
///
/// Only a boolean `true` in the ID token's `admin` custom claim admits a
/// user ([CheckAdminAccess]). A claim granted or revoked later arrives with
/// the next token refresh; a write refused for permission refreshes the
/// token, and without the claim the gate leaves the page. The first admin
/// is granted with the forge's `tools/set_admin.sh`; the Users section
/// grants the others.
///
/// ## App setup
///
/// - forge_functions' callables, configured and exported by the app's
///   `functions/` in each setup's `functionsRegion`, with the names the
///   setup's `...Function` fields give: `sendAnnouncementFunction` and
///   `cancelAnnouncementFunction`, the `admin...UserFunction`s,
///   `adminSetAdminFunction` and, with RevenueCat,
///   `adminGrantPremiumFunction`, `adminRevokePremiumFunction` and
///   `adminSyncPremiumFunction`, `appSettingsGetFunction`,
///   `appSettingsPublishFunction` and `appSettingsHistoryFunction`,
///   `dashboardRangeFunction`, `dashboardRefreshFunction` and, with
///   RevenueCat, `dashboardBillingFunction`, and `sendSupportReplyFunction` (its
///   `from` and `subject` are [SupportInboxSetup.replyFrom] and
///   [SupportInboxSetup.replySubject]). They refuse a caller without the
///   claim. Without RevenueCat the users' and dashboard's configs leave
///   out `revenueCat`: they need no secret, and the dashboard takes no
///   revenue.
/// - Firestore rules that let an admin read the `announcements` collection
///   (the announcement functions' collection must be that one),
///   [DashboardSetup.collection], which `dashboardNightlyFunction` writes,
///   and every user's [SupportInboxSetup.feedback] collection (a
///   collection group, with a composite index on `status` and
///   `createdAt`) with its `replies`, and update a thread's `status`.
library;

export 'src/access/admin_access_module.dart';
export 'src/access/domain/access_usecases.dart' show CheckAdminAccess;
export 'src/access/domain/admin_access_repository.dart';
export 'src/announcements/announcement_admin_module.dart';
export 'src/announcements/announcements_setup.dart';
export 'src/announcements/presentation/announcements_page.dart';
export 'src/app_settings/app_settings_admin_module.dart';
export 'src/app_settings/app_settings_setup.dart';
export 'src/app_settings/domain/app_settings.dart'
    show SettingGroup, SettingKind, SettingSpec;
export 'src/app_settings/presentation/app_settings_page.dart';
export 'src/dashboard/dashboard_admin_module.dart';
export 'src/dashboard/dashboard_setup.dart';
export 'src/dashboard/domain/dashboard.dart'
    show
        DashboardMetrics,
        DashboardTile,
        FactSection,
        FunnelStep,
        PaywallTestSetup,
        TileKind;
export 'src/dashboard/presentation/dashboard_format.dart'
    show countLabel, unknownLabel;
export 'src/dashboard/presentation/dashboard_page.dart';
export 'src/shell/admin_app.dart';
export 'src/shell/admin_form.dart';
export 'src/shell/admin_panel.dart' show AdminPanel, AdminSection;
export 'src/shell/admin_text.dart';
export 'src/shell/editor_status.dart';
export 'src/shell/filter_column.dart';
export 'src/shell/page_header.dart';
export 'src/shell/problem_card.dart';
export 'src/shell/publishing.dart';
export 'src/shell/table_sort.dart';
export 'src/shell/unload_guard.dart';
export 'src/support/presentation/support_inbox_section.dart'
    show supportInboxSection;
export 'src/support/support_inbox_admin_module.dart';
export 'src/support/support_inbox_setup.dart';
export 'src/users/presentation/users_format.dart' show userDateLabel;
export 'src/users/presentation/users_section.dart';
export 'src/users/user_admin_module.dart';
export 'src/users/users_setup.dart' show UserActivity, UsersSetup;
