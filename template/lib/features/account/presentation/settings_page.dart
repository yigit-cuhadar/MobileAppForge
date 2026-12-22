import 'package:forge_account/forge_account.dart';
import 'package:forge_support/forge_support.dart';
import 'package:forge_ui/forge_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router.dart';
import 'delete_account.dart';

/// Settings: Help & feedback, the analytics consent switch and the privacy
/// policy, then deleting the account. Needs `ConsentCubit` and `AuthCubit`
/// above it.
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
              ListRowCard(
                children: [
                  DeleteAccountRow(
                    onTap: () => context.push(Routes.accountDelete),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}
