/// Ready-made authentication: email and password, Google and Apple sign-in,
/// guest sessions that upgrade in place, and email verification, on
/// Firebase Auth.
///
/// Register `AuthModule()` after `initFirebase`; the modules that read the
/// user (forge_account's `AccountModule`, the app's own) need it.
/// `AuthModule(guestStart: true)` makes the app always have a user: a
/// signed-out session becomes an anonymous guest. With
/// `signOutAfterReinstall: true` a reinstall starts fresh: the first launch
/// of an install signs out the session Firebase kept in the iOS or macOS
/// Keychain ([SignOutAfterReinstall]); turn it on before the first
/// release, as turning it on in an update signs every user out once. It
/// registers the [AuthRepository], every use case, [AuthCubit] as a
/// singleton, and [AuthFormCubit] and [EmailVerificationCubit] as
/// factories.
///
/// ## Flow
///
/// - [AuthCubit] is the app-wide session: [AuthUnknown] (splash),
///   [Authenticated] or [Unauthenticated]. The app's router listens to it
///   and redirects; no page here navigates on success. With guest start,
///   [Unauthenticated] only means the guest sign-in failed;
///   [AuthCubit.retryGuestSignIn] tries again.
/// - [AuthPage] is the sign-in screen: the app's mark, name, tagline,
///   terms and privacy links, and the [SocialProvider]s to offer. For a
///   guest, creating an account or a provider sign-in links the guest
///   (same uid); signing in to an existing account discards the guest
///   after the user confirms.
/// - [SignUpWithEmail] mails the verification link at once. While
///   [AuthUser.needsEmailVerification] the app's router shows
///   [EmailVerificationPage], which checks for the verification by itself
///   and offers Resend and a change of address.
/// - [showLinkAccountSheet] asks a guest to keep their data in an account.
/// - [AuthStrings] holds every user-facing text; pass your own to
///   localize. [ProviderMark] is the provider logo for a sign-in button.
/// - Deleting an account may need a recent sign-in: [Reauthenticate],
///   [ReauthenticateWithProvider] and, for the server's Apple token
///   revocation, [ReauthenticateWithAppleCode] (forge_account uses them).
///
/// ## App setup
///
/// Firebase Auth: enable every provider offered, in both projects. Email
/// and Anonymous (guests, and the guest link on [AuthPage]) go in
/// `firebase.json` under `"auth": {"providers": {...}}` and are deployed
/// with `firebase deploy --only auth`; Apple is enabled by hand in the
/// console (Authentication, Sign-in method), with no Services ID.
///
/// Apple (iOS only; Android would need a Services ID): the
/// `com.apple.developer.applesignin` entitlement on the Runner, which the
/// template's `Runner.entitlements` holds.
///
/// Google: on iOS the iOS OAuth client as `iosClientId` in the app's
/// `FirebaseOptions` and its reversed id as a URL scheme in `Info.plist`;
/// on Android a `google-services.json` that holds the project's web OAuth
/// client, and the signing key's SHA-1 added to the Firebase app.
library;

export 'src/auth_module.dart';
export 'src/domain/auth_repository.dart';
export 'src/domain/auth_usecases.dart';
export 'src/domain/auth_user.dart';
export 'src/domain/install_marker.dart';
export 'src/presentation/auth_cubit.dart';
export 'src/presentation/auth_form_cubit.dart';
export 'src/presentation/auth_page.dart';
export 'src/presentation/auth_strings.dart';
export 'src/presentation/email_verification_cubit.dart';
export 'src/presentation/email_verification_page.dart';
export 'src/presentation/link_account_sheet.dart';
export 'src/presentation/provider_mark.dart';
