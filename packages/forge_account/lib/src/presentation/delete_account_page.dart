import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:forge_auth/forge_auth.dart';
import 'package:forge_core/forge_core.dart';
import 'package:forge_ui/forge_ui.dart';

import '../domain/account_repository.dart';
import 'account_strings.dart';
import 'delete_account_cubit.dart';

/// What deleting removes, then a confirmation, a sign-in again (password or
/// a linked provider) when the server wants a recent one, and the deletion.
/// Afterwards the user is signed out. Needs `AuthCubit` above it.
class DeleteAccountPage extends StatelessWidget {
  const DeleteAccountPage({super.key, required this.strings});

  final DeleteAccountStrings strings;

  @override
  Widget build(BuildContext context) => BlocProvider(
    create: (_) => sl<DeleteAccountCubit>(),
    child: _DeleteAccountView(strings),
  );
}

class _DeleteAccountView extends StatelessWidget {
  const _DeleteAccountView(this.strings);

  final DeleteAccountStrings strings;

  @override
  Widget build(BuildContext context) {
    final user = context.select((AuthCubit auth) => auth.user);
    final email = user == null || user.isAnonymous ? null : user.email;
    return BlocConsumer<DeleteAccountCubit, DeleteAccountState>(
      listenWhen: (previous, current) => previous != current,
      listener: (context, state) {
        if (state.status == DeleteStatus.needsSignIn) {
          unawaited(_askSignIn(context, state));
          return;
        }
        final message = switch (state) {
          DeleteAccountState(status: DeleteStatus.failed, :final failure?) =>
            _failureText(strings, failure),
          // Only a retry has a cause that is a failure of its own; the card
          // says the rest.
          DeleteAccountState(
            status: DeleteStatus.partlyDeleted,
            failure: PartlyDeletedFailure(
              cause: NetworkFailure() || DeletionUnknownFailure(),
            ),
          ) =>
            strings.finishOffline,
          _ => null,
        };
        if (message != null) {
          showForgeSnackbar(context, message: message, error: true);
        }
      },
      // A deletion begun, the user may only finish it: the account is
      // unusable, or may be.
      builder: (context, state) {
        final begun = state.begun;
        final deleting = state.status == DeleteStatus.deleting;
        final colors = ForgeStyle.of(context).colors;
        final text = Theme.of(context).textTheme;
        final strong = text.bodyMedium!.copyWith(fontWeight: FontWeight.w600);
        final muted = text.bodySmall!.copyWith(color: colors.inkMuted);
        return PopScope(
          canPop: state.canLeave,
          child: Scaffold(
            appBar: ForgeAppBar(
              title: email == null ? strings.guestTitle : strings.title,
              back: state.canLeave,
            ),
            body: PageBody(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(
                  Gap.md,
                  Gap.xs,
                  Gap.md,
                  Gap.md,
                ),
                children: [
                  SettingsColumn(
                    children: [
                      if (begun != null)
                        _BegunCard(
                          // A new one, scrolled to again, when it changes.
                          key: ValueKey(begun),
                          title: begun == DeleteStatus.unknown
                              ? strings.unknown
                              : strings.almostDone,
                          retry: strings.finish,
                          retrying: deleting,
                          onRetry: context.read<DeleteAccountCubit>().delete,
                        ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(
                          Gap.xs,
                          Gap.xs,
                          Gap.xs,
                          0,
                        ),
                        child: Text(
                          strings.intro,
                          style: text.bodyLarge!.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      ListRowCard(
                        children: [
                          for (final item in strings.removes(email))
                            ListRow(
                              title: item,
                              leading: ForgeIcon(
                                ForgeIcons.removeCircle,
                                size: 20,
                                color: colors.danger,
                              ),
                            ),
                        ],
                      ),
                      for (final note in strings.notes)
                        Text(note, style: muted),
                      Text(strings.after, style: strong),
                      ForgeButton(
                        label: email == null
                            ? strings.guestTitle
                            : strings.title,
                        variant: ForgeButtonVariant.danger,
                        loading: deleting && begun == null,
                        onPressed: begun == null
                            ? () => _confirm(context)
                            : null,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  /// "Delete everything?". A user with Apple linked confirms with Apple,
  /// whose sign-in is revoked before deleting (App Store rule), so the
  /// Delete button is "Continue with Apple" for them.
  Future<void> _confirm(BuildContext context) async {
    final cubit = context.read<DeleteAccountCubit>();
    final apple =
        context.read<AuthCubit>().user?.signInMethods.contains(
          SignInMethod.apple,
        ) ??
        false;
    final confirmed = await showForgeDialog<bool>(
      context: context,
      builder: (dialog) => ForgeDialog(
        title: strings.confirmTitle,
        message: apple ? strings.confirmAppleBody : strings.confirmBody,
        action: apple
            ? SignInProviderButtons(
                apple: SignInProvider(
                  mark: const ProviderMark(SocialProvider.apple, enabled: true),
                  label: strings.continueWithApple,
                  onPressed: () => Navigator.pop(dialog, true),
                ),
                signingInLabel: strings.signingIn,
              )
            : ForgeButton(
                label: strings.confirm,
                variant: ForgeButtonVariant.danger,
                onPressed: () => Navigator.pop(dialog, true),
              ),
        cancel: ForgeButton(
          label: strings.cancel,
          variant: ForgeButtonVariant.secondary,
          onPressed: () => Navigator.pop(dialog, false),
        ),
      ),
    );
    if (confirmed != true) return;
    await (apple ? cubit.deleteWithApple() : cubit.delete());
  }

  /// Asks for the password, the linked providers, or both. A user with
  /// neither known is asked for the password, as before sign-in methods.
  /// While nobody can tell whether the account is deleted, one with Apple
  /// linked is asked for Apple only: any other sign-in would delete it
  /// without revoking Apple's (App Store rule).
  Future<void> _askSignIn(
    BuildContext context,
    DeleteAccountState state,
  ) async {
    final cubit = context.read<DeleteAccountCubit>();
    final methods =
        context.read<AuthCubit>().user?.signInMethods ?? const <SignInMethod>{};
    final apple = methods.contains(SignInMethod.apple);
    final onlyApple = apple && state.begun == DeleteStatus.unknown;
    final providers = {
      if (methods.contains(SignInMethod.google) && !onlyApple)
        SocialProvider.google,
      if (apple) SocialProvider.apple,
    };
    // A String is a password, a SocialProvider a provider to sign in with.
    final answer = await showForgeDialog<Object>(
      context: context,
      builder: (context) => _SignInDialog(
        strings: strings,
        password:
            (methods.contains(SignInMethod.email) && !onlyApple) ||
            providers.isEmpty,
        providers: providers,
        error: switch (state) {
          DeleteAccountState(failure: null) => null,
          DeleteAccountState(failure: NetworkFailure(), begun: _?) =>
            strings.finishOffline,
          DeleteAccountState(:final failure?) => _failureText(strings, failure),
        },
      ),
    );
    switch (answer) {
      case final String password:
        await cubit.confirmPassword(password);
      case final SocialProvider provider:
        await cubit.confirmWithProvider(provider);
      default:
        cubit.cancel();
    }
  }

  static String _failureText(DeleteAccountStrings strings, Failure failure) =>
      switch (failure) {
        DeletionUnavailableFailure() => strings.unavailable,
        // Apple's codes are not a password's: only offline and another
        // account keep their own words.
        AppleRevokeFailure(cause: NetworkFailure()) => strings.offline,
        AppleRevokeFailure(cause: AuthFailure(code: 'user-mismatch')) =>
          strings.otherAccount,
        AppleRevokeFailure() => strings.failed,
        NetworkFailure() => strings.offline,
        AuthFailure(code: 'invalid-credential' || 'wrong-password') =>
          strings.passwordWrong,
        AuthFailure(code: 'user-mismatch') => strings.otherAccount,
        AuthFailure(code: 'too-many-requests') => strings.tooManyRequests,
        _ => strings.failed,
      };
}

/// What a deletion begun and not finished is at, and the retry. The button
/// that led here is at the page's end, so on a page longer than the screen
/// the card scrolls itself into view.
class _BegunCard extends StatefulWidget {
  const _BegunCard({
    super.key,
    required this.title,
    required this.retry,
    required this.retrying,
    required this.onRetry,
  });

  final String title;
  final String retry;
  final bool retrying;
  final VoidCallback onRetry;

  @override
  State<_BegunCard> createState() => _BegunCardState();
}

class _BegunCardState extends State<_BegunCard> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(
        Scrollable.ensureVisible(
          context,
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 300),
          alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtStart,
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) => SectionCard.plain(
    title: widget.title,
    child: ForgeButton(
      label: widget.retry,
      loading: widget.retrying,
      onPressed: widget.onRetry,
    ),
  );
}

/// "Confirm it's you": the password field and Delete when the user has a
/// password, then "or" and a button per linked provider; without a password
/// only the provider buttons, which sign in and delete at once.
class _SignInDialog extends StatefulWidget {
  const _SignInDialog({
    required this.strings,
    required this.password,
    required this.providers,
    this.error,
  });

  final DeleteAccountStrings strings;
  final bool password;
  final Set<SocialProvider> providers;

  /// Why the previous sign-in did not work.
  final String? error;

  @override
  State<_SignInDialog> createState() => _SignInDialogState();
}

class _SignInDialogState extends State<_SignInDialog> {
  final _password = TextEditingController();

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  void _submit() {
    if (_password.text.isEmpty) return;
    Navigator.pop(context, _password.text);
  }

  SignInProvider? _provider(
    DeleteAccountStrings strings,
    SocialProvider provider,
  ) => widget.providers.contains(provider)
      ? SignInProvider(
          mark: ProviderMark(provider, enabled: true),
          label: switch (provider) {
            SocialProvider.google => strings.continueWithGoogle,
            SocialProvider.apple => strings.continueWithApple,
          },
          onPressed: () => Navigator.pop(context, provider),
        )
      : null;

  @override
  Widget build(BuildContext context) {
    final strings = widget.strings;
    final providers = widget.providers.isEmpty
        ? null
        : SignInProviderButtons(
            apple: _provider(strings, SocialProvider.apple),
            google: _provider(strings, SocialProvider.google),
            signingInLabel: strings.signingIn,
          );
    final cancel = ForgeButton(
      label: strings.cancel,
      variant: ForgeButtonVariant.secondary,
      onPressed: () => Navigator.pop(context),
    );
    if (!widget.password && providers != null) {
      final error = widget.error;
      return ForgeDialog(
        title: strings.signInTitle,
        message: switch (widget.providers.toList()) {
          [SocialProvider.google] => strings.signInGoogleBody,
          [SocialProvider.apple] => strings.signInAppleBody,
          _ => strings.signInBody,
        },
        field: error == null
            ? null
            : Text(
                error,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall!
                    .copyWith(color: ForgeStyle.of(context).colors.danger),
              ),
        action: providers,
        cancel: cancel,
      );
    }
    return ForgeDialog(
      title: strings.signInTitle,
      message: strings.passwordBody,
      field: ForgeTextField(
        label: strings.password,
        controller: _password,
        obscure: true,
        autofocus: true,
        autofillHints: const [AutofillHints.password],
        errorText: widget.error,
        onSubmitted: (_) => _submit(),
      ),
      action: ForgeButton(
        label: strings.confirm,
        variant: ForgeButtonVariant.danger,
        onPressed: _submit,
      ),
      alternative: providers == null
          ? null
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: Gap.md,
              children: [
                OrDivider(label: strings.signInOr),
                providers,
              ],
            ),
      cancel: cancel,
    );
  }
}
