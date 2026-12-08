import 'package:firebase_auth/firebase_auth.dart';
import 'package:forge_core/forge_core.dart';
import 'package:get_it/get_it.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'data/firebase_auth_repository.dart';
import 'data/native_google_sign_in.dart';
import 'data/preferences_install_marker.dart';
import 'domain/auth_repository.dart';
import 'domain/auth_usecases.dart';
import 'presentation/auth_cubit.dart';
import 'presentation/auth_form_cubit.dart';
import 'presentation/email_verification_cubit.dart';

/// Registers the auth feature. Call after Firebase is initialized.
///
/// With [guestStart], the app always has a user: a signed-out session becomes
/// an anonymous guest, which signing up later upgrades in place.
///
/// With [signOutAfterReinstall], the first launch of an install signs out
/// the session it finds before any user is emitted, so a reinstall starts
/// fresh (on iOS and macOS Firebase keeps its user in the Keychain, which
/// survives deleting the app). Turn it on before the app's first release:
/// turned on in an update, it signs every existing user out once.
///
/// Google signs in natively on Android and iOS. The app gives the iOS OAuth
/// client as `iosClientId` in its `FirebaseOptions` and that client's
/// reversed id as a URL scheme in `Info.plist`. On Android its
/// `google-services.json` must hold the project's web OAuth client, and
/// Firebase must know the signing key's SHA-1.
class AuthModule implements FeatureModule {
  const AuthModule({
    this.guestStart = false,
    this.signOutAfterReinstall = false,
  });

  final bool guestStart;
  final bool signOutAfterReinstall;

  @override
  void register(GetIt sl) {
    if (signOutAfterReinstall) {
      sl.registerLazySingleton(
        () => SignOutAfterReinstall(
          sl(),
          PreferencesInstallMarker(SharedPreferencesAsync()),
        ),
      );
    }
    sl
      ..registerLazySingleton<AuthRepository>(
        () => FirebaseAuthRepository(
          FirebaseAuth.instance,
          NativeGoogleSignIn(
            iosClientId: FirebaseAuth.instance.app.options.iosClientId,
          ),
        ),
      )
      ..registerFactory(
        () => WatchAuthUser(
          sl(),
          signOutAfterReinstall: signOutAfterReinstall ? sl() : null,
        ),
      )
      ..registerFactory(() => SignInAnonymously(sl()))
      ..registerFactory(() => GetCurrentUser(sl()))
      ..registerFactory(() => SignInWithEmail(sl()))
      ..registerFactory(() => SignUpWithEmail(sl()))
      ..registerFactory(() => SignInWithProvider(sl()))
      ..registerFactory(() => SendPasswordReset(sl()))
      ..registerFactory(() => SendEmailVerification(sl()))
      ..registerFactory(() => ReloadUser(sl()))
      ..registerFactory(() => ChangeEmail(sl()))
      ..registerFactory(() => GetVerificationSentAt(sl()))
      ..registerFactory(() => SignOut(sl()))
      ..registerFactory(() => DeleteAccount(sl()))
      ..registerFactory(() => Reauthenticate(sl()))
      ..registerFactory(() => ReauthenticateWithProvider(sl()))
      ..registerFactory(() => ReauthenticateWithAppleCode(sl()))
      ..registerLazySingleton(
        () => AuthCubit(
          watchAuthUser: sl(),
          signOut: sl(),
          deleteAccount: sl(),
          signInAnonymously: guestStart ? sl() : null,
        ),
      )
      ..registerFactory(
        () => AuthFormCubit(
          signInWithEmail: sl(),
          signUpWithEmail: sl(),
          signInWithProvider: sl(),
          sendPasswordReset: sl(),
          getCurrentUser: sl(),
          signInAnonymously: sl(),
        ),
      )
      ..registerFactory(
        () => EmailVerificationCubit(
          reloadUser: sl(),
          sendEmailVerification: sl(),
          changeEmail: sl(),
          getVerificationSentAt: sl(),
          signOut: sl(),
        ),
      );
  }
}
