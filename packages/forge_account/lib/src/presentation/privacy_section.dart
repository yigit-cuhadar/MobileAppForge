import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:forge_ui/forge_ui.dart';

import 'account_strings.dart';
import 'consent_cubit.dart';

/// A settings group: the app's [leading] rows, the analytics consent switch
/// and the privacy policy, which [onPolicy] opens. The switch waits for the
/// user's answer to be read; an answer not saved shows a snackbar. Needs
/// [ConsentCubit] above it.
class PrivacySection extends StatelessWidget {
  const PrivacySection({
    super.key,
    required this.strings,
    this.leading = const [],
    required this.onPolicy,
  });

  final PrivacyStrings strings;
  final List<Widget> leading;
  final VoidCallback onPolicy;

  @override
  Widget build(BuildContext context) =>
      BlocConsumer<ConsentCubit, ConsentState>(
        listenWhen: (previous, current) =>
            current.failure != null && current.failure != previous.failure,
        listener: (context, _) => showForgeSnackbar(
          context,
          message: strings.saveFailed,
          error: true,
        ),
        builder: (context, state) => SettingsGroup(
          title: strings.title,
          rows: [
            ...leading,
            ListRow(
              title: strings.shareUsage,
              detail: strings.shareUsageInfo,
              trailing: ForgeSwitch(
                value: state.sharing,
                onChanged: state.loaded
                    ? context.read<ConsentCubit>().answer
                    : null,
              ),
            ),
            ListRow(
              title: strings.policy,
              end: ListRowEnd.external,
              onTap: onPolicy,
            ),
          ],
        ),
      );
}
