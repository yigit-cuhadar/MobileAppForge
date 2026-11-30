/// A Flutter-web admin panel: the menu shell behind an admin-claim gate,
/// its form and table parts, and the dashboard, announcements, users and
/// app settings sections.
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
export 'src/users/presentation/users_format.dart' show userDateLabel;
export 'src/users/presentation/users_section.dart';
export 'src/users/user_admin_module.dart';
export 'src/users/users_setup.dart' show UserActivity, UsersSetup;
