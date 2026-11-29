import 'package:forge_ui/forge_ui.dart';
import 'package:material_ui/material_ui.dart';

import 'notification_access_cubit.dart';

/// The text of [turnOnNotifying]'s dialogs, from the app.
class NotificationPermissionStrings {
  const NotificationPermissionStrings({
    required this.askTitle,
    required this.allow,
    required this.notNow,
    required this.refusedTitle,
    required this.refusedMessage,
    required this.openSettings,
    required this.close,
  });

  /// The app's own question.
  final String askTitle;
  final String allow;
  final String notNow;

  /// Shown when the device refuses, with the way to its settings.
  final String refusedTitle;
  final String refusedMessage;
  final String openSettings;
  final String close;
}

/// Turns on something that notifies, after making sure the device lets the
/// app notify: asked in the app first in a permission dialog with one line,
/// the [reason] (unless [access] says the device already allows), then the
/// system, and pointed to the system settings when the device refuses.
/// [store] keeps the wish either way, so it works once notifications are
/// allowed; "Not now" leaves everything as it was.
Future<void> turnOnNotifying(
  BuildContext context, {
  required NotificationAccessCubit access,
  required NotificationPermissionStrings strings,
  required String reason,
  required Future<void> Function() store,
}) async {
  if (access.state.allowed != true &&
      !await _explain(context, strings, reason)) {
    return;
  }
  final allowed = await access.allow();
  await store();
  if (!allowed && context.mounted) {
    await _showRefused(context, strings, access);
  }
}

Future<bool> _explain(
  BuildContext context,
  NotificationPermissionStrings strings,
  String reason,
) async {
  final allow = await showForgeDialog<bool>(
    context: context,
    builder: (context) => PermissionPrompt.dialog(
      icon: ForgeIcons.notifications,
      title: strings.askTitle,
      message: reason,
      allowLabel: strings.allow,
      onAllow: () => Navigator.pop(context, true),
      notNowLabel: strings.notNow,
      onNotNow: () => Navigator.pop(context, false),
    ),
  );
  return allow ?? false;
}

/// Says that the device does not let the app notify, with the way to its
/// settings.
Future<void> _showRefused(
  BuildContext context,
  NotificationPermissionStrings strings,
  NotificationAccessCubit access,
) async {
  final open = await showForgeDialog<bool>(
    context: context,
    builder: (context) => ForgeDialog(
      title: strings.refusedTitle,
      message: strings.refusedMessage,
      action: ForgeButton(
        label: strings.openSettings,
        onPressed: () => Navigator.pop(context, true),
      ),
      cancel: ForgeButton(
        label: strings.close,
        variant: ForgeButtonVariant.secondary,
        onPressed: () => Navigator.pop(context, false),
      ),
    ),
  );
  if (open ?? false) await access.openSettings();
}
