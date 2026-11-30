import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:forge_account/forge_account.dart';
import 'package:forge_auth/forge_auth.dart';
import 'package:forge_ui/forge_ui.dart';
import 'package:material_ui/material_ui.dart';

/// The delete-account page's text: the package's defaults, with what this
/// app's server deletes.
const deleteAccountStrings = DeleteAccountStrings(removes: _removes, notes: []);

List<String> _removes(String? email) => [
  'Your data in the app',
  if (email != null) 'Your sign-in ($email)',
];

/// The settings row opening the delete-account page, worded for a guest
/// ("Delete my data") or an account. Needs `AuthCubit` above it.
class DeleteAccountRow extends StatelessWidget {
  const DeleteAccountRow({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final guest = context.select(
      (AuthCubit auth) => auth.user?.isAnonymous ?? false,
    );
    return ListRow(
      title: guest
          ? deleteAccountStrings.guestTitle
          : deleteAccountStrings.title,
      destructive: true,
      onTap: onTap,
    );
  }
}
