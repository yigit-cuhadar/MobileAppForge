import 'package:go_router/go_router.dart';

import '../../shell/admin_panel.dart';
import 'support_inbox_page.dart';

/// The menu's Support inbox under [group], with its count of New threads.
/// Needs `SupportInboxAdminModule`.
AdminSection supportInboxSection({String? group}) => AdminSection(
  group: group,
  label: 'Support inbox',
  count: const NewThreadCount(),
  path: supportInboxPath,
  route: GoRoute(
    path: supportInboxPath,
    builder: (_, _) => const SupportInboxPage(),
  ),
);

/// Where the Support inbox opens.
const supportInboxPath = '/support';
