import 'package:forge_account/forge_account.dart';
import 'package:forge_support/forge_support.dart';
import 'package:forge_ui/forge_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router.dart';
// functions:start
import 'delete_account.dart';
// functions:end

/// Settings: Help & feedback, the analytics consent switch and the privacy
// functions:start
/// policy, then deleting the account. Needs `ConsentCubit` and `AuthCubit`
/// above it.
// functions:end
// no-functions:start
/// policy. Needs `ConsentCubit` above it.
// no-functions:end
class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const ForgeAppBar(title: 'Settings'),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(Gap.md, Gap.xs, Gap.md, Gap.md),
        children: [
          SettingsColumn(
            children: [
              PrivacySection(
                strings: const PrivacyStrings(),
                leading: [
                  ListRow(
                    title: const FeedbackStrings().title,
                    end: ListRowEnd.chevron,
                    onTap: () => context.push(Routes.feedback),
                  ),
                ],
                // Placeholder until the app has its privacy policy.
                onPolicy: () {},
              ),
              // functions:start
              ListRowCard(
                children: [
                  DeleteAccountRow(
                    onTap: () => context.push(Routes.accountDelete),
                  ),
                ],
              ),
              // functions:end
            ],
          ),
        ],
      ),
    );
  }
}
