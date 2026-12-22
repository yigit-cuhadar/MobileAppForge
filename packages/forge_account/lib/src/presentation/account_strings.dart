/// User-facing text of the delete-account page. What deleting removes and
/// the notes under it are the app's own.
class DeleteAccountStrings {
  const DeleteAccountStrings({
    required this.removes,
    required this.notes,
    this.title = 'Delete account',
    this.guestTitle = 'Delete my data',
    this.intro = 'This permanently deletes from our servers, right away:',
    this.after = "You'll be signed out. This can't be undone.",
    this.almostDone =
        'Almost done: your data is deleted, but your sign-in is not yet. '
        'Try again to finish.',
    this.unknown =
        "The connection was lost, so we can't tell whether your account is "
        'deleted. Connect to the internet and try again.',
    this.finish = 'Try again',
    this.finishOffline =
        "Couldn't finish. Check your internet connection and try again.",
    this.confirmTitle = 'Delete everything?',
    this.confirmBody = 'Your data will be gone for good.',
    this.confirmAppleBody =
        'Your data will be gone for good. Sign in with Apple to confirm.',
    this.confirm = 'Delete',
    this.cancel = 'Cancel',
    this.signInTitle = "Confirm it's you",
    this.passwordBody = 'Enter your password to delete your account.',
    this.signInBody = 'Sign in again to delete your account.',
    this.signInGoogleBody = 'Sign in with Google again to delete your account.',
    this.signInAppleBody = 'Sign in with Apple again to delete your account.',
    this.signInOr = 'or',
    this.password = 'Password',
    this.continueWithGoogle = 'Continue with Google',
    this.continueWithApple = 'Continue with Apple',
    this.signingIn = 'Signing in…',
    this.unavailable =
        "Deleting accounts isn't available yet, so nothing was deleted.",
    this.offline =
        "You're offline, so nothing was deleted. Connect to the internet "
        'and try again.',
    this.passwordWrong = 'That password is incorrect',
    this.otherAccount =
        "That's a different account. Sign in with the one you use here.",
    this.tooManyRequests = 'Too many attempts. Try again later',
    this.failed = "Couldn't delete your data. Try again",
  });

  /// What the server deletes, one row each; [email] is the signed-in
  /// account's, null for a guest.
  final List<String> Function(String? email) removes;

  /// Muted lines under [removes]: what happens on the device, what is not
  /// deleted.
  final List<String> notes;

  /// The page's title and its button, for an account and for a guest.
  final String title;
  final String guestTitle;
  final String intro;

  /// Under [notes], before the button.
  final String after;

  /// Over a retry when only the sign-in is left.
  final String almostDone;

  /// Over a retry when the server's answer was lost: the account may be
  /// deleted or not.
  final String unknown;

  /// The retry under [almostDone] and [unknown].
  final String finish;

  /// When that retry, or the sign-in it asks for, found no connection;
  /// unlike [offline] it does not say that nothing was deleted.
  final String finishOffline;

  final String confirmTitle;
  final String confirmBody;

  /// [confirmBody] for a user with Apple linked, who confirms with Apple.
  final String confirmAppleBody;
  final String confirm;
  final String cancel;

  /// The renewed sign-in dialog: its title, and its text with a password,
  /// with providers only, with Google only and with Apple only.
  final String signInTitle;
  final String passwordBody;
  final String signInBody;
  final String signInGoogleBody;
  final String signInAppleBody;

  /// Between the password and the providers.
  final String signInOr;
  final String password;
  final String continueWithGoogle;
  final String continueWithApple;
  final String signingIn;

  /// Why deleting failed: the server cannot delete yet, offline, a wrong
  /// password, another account signed in to, too many attempts, anything
  /// else.
  final String unavailable;
  final String offline;
  final String passwordWrong;
  final String otherAccount;
  final String tooManyRequests;
  final String failed;
}

/// User-facing text of the privacy section.
class PrivacyStrings {
  const PrivacyStrings({
    this.title = 'Privacy',
    this.shareUsage = 'Share usage data',
    this.shareUsageInfo = 'Usage statistics and crash reports',
    this.policy = 'Privacy policy',
    this.saveFailed = "Couldn't save your choice. Try again",
  });

  final String title;

  /// The analytics consent switch's title and detail.
  final String shareUsage;
  final String shareUsageInfo;
  final String policy;

  /// An answer could not be saved.
  final String saveFailed;
}
