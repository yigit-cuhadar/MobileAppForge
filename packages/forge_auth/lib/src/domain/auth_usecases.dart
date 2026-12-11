import 'package:forge_core/forge_core.dart';

import 'auth_repository.dart';
import 'auth_user.dart';
import 'install_marker.dart';

typedef EmailCredentials = ({String email, String password});
typedef ProviderSignIn = ({SocialProvider provider, bool replaceGuest});

/// With [signOutAfterReinstall], the stream starts once that has run, so
/// no session left from a previous install is ever emitted.
class WatchAuthUser {
  const WatchAuthUser(this._repository, {this.signOutAfterReinstall});
  final AuthRepository _repository;
  final SignOutAfterReinstall? signOutAfterReinstall;

  /// Without [signOutAfterReinstall], the repository's stream itself, so
  /// its first event is not delayed past a listener's subscription.
  Stream<AuthUser?> call() {
    final signOut = signOutAfterReinstall;
    if (signOut == null) return _repository.watchUser();
    return () async* {
      await signOut();
      yield* _repository.watchUser();
    }();
  }
}

/// Signs out a session the first launch of an install finds: on iOS and
/// macOS Firebase keeps its user in the Keychain, which deleting the app
/// leaves behind. Runs once per launch; every call returns that run. When
/// the mark cannot be read or the sign-out fails it changes nothing, and
/// the next launch tries again.
class SignOutAfterReinstall {
  SignOutAfterReinstall(this._repository, this._marker);
  final AuthRepository _repository;
  final InstallMarker _marker;
  Future<void>? _run;

  Future<void> call() => _run ??= _signOutOnce();

  Future<void> _signOutOnce() async {
    if ((await _marker.isMarked()).valueOrNull ?? true) return;
    if (_repository.currentUser != null &&
        !(await _repository.signOut()).isOk) {
      return;
    }
    await _marker.mark();
  }
}

class GetCurrentUser {
  const GetCurrentUser(this._repository);
  final AuthRepository _repository;

  AuthUser? call() => _repository.currentUser;
}

class SignInAnonymously implements UseCase<AuthUser, NoParams> {
  const SignInAnonymously(this._repository);
  final AuthRepository _repository;

  @override
  Future<Result<AuthUser>> call([NoParams params = const NoParams()]) =>
      _repository.signInAnonymously();
}

class SignInWithEmail implements UseCase<AuthUser, EmailCredentials> {
  const SignInWithEmail(this._repository);
  final AuthRepository _repository;

  @override
  Future<Result<AuthUser>> call(EmailCredentials params) =>
      _repository.signInWithEmail(params.email.trim(), params.password);
}

/// Creates the account (or links the guest) and mails the verification
/// link at once.
class SignUpWithEmail implements UseCase<AuthUser, EmailCredentials> {
  const SignUpWithEmail(this._repository);
  final AuthRepository _repository;

  @override
  Future<Result<AuthUser>> call(EmailCredentials params) async {
    final result = await _repository.signUpWithEmail(
      params.email.trim(),
      params.password,
    );
    // A failed send leaves the account as it is; the user resends it from
    // the verification page.
    if (result.isOk) await _repository.sendEmailVerification();
    return result;
  }
}

class SignInWithProvider implements UseCase<AuthUser, ProviderSignIn> {
  const SignInWithProvider(this._repository);
  final AuthRepository _repository;

  @override
  Future<Result<AuthUser>> call(ProviderSignIn params) => _repository
      .signInWithProvider(params.provider, replaceGuest: params.replaceGuest);
}

class SendPasswordReset implements UseCase<void, String> {
  const SendPasswordReset(this._repository);
  final AuthRepository _repository;

  @override
  Future<Result<void>> call(String params) =>
      _repository.sendPasswordReset(params.trim());
}

class SendEmailVerification implements UseCase<void, NoParams> {
  const SendEmailVerification(this._repository);
  final AuthRepository _repository;

  @override
  Future<Result<void>> call([NoParams params = const NoParams()]) =>
      _repository.sendEmailVerification();
}

class ChangeEmail implements UseCase<void, String> {
  const ChangeEmail(this._repository);
  final AuthRepository _repository;

  @override
  Future<Result<void>> call(String params) =>
      _repository.changeEmail(params.trim());
}

class GetVerificationSentAt {
  const GetVerificationSentAt(this._repository);
  final AuthRepository _repository;

  DateTime? call() => _repository.verificationSentAt;
}

class ReloadUser implements UseCase<AuthUser, NoParams> {
  const ReloadUser(this._repository);
  final AuthRepository _repository;

  @override
  Future<Result<AuthUser>> call([NoParams params = const NoParams()]) =>
      _repository.reloadUser();
}

class SignOut implements UseCase<void, NoParams> {
  const SignOut(this._repository);
  final AuthRepository _repository;

  @override
  Future<Result<void>> call([NoParams params = const NoParams()]) =>
      _repository.signOut();
}

class DeleteAccount implements UseCase<void, NoParams> {
  const DeleteAccount(this._repository);
  final AuthRepository _repository;

  @override
  Future<Result<void>> call([NoParams params = const NoParams()]) =>
      _repository.deleteAccount();
}

class Reauthenticate implements UseCase<void, String> {
  const Reauthenticate(this._repository);
  final AuthRepository _repository;

  @override
  Future<Result<void>> call(String params) =>
      _repository.reauthenticate(params);
}

class ReauthenticateWithProvider implements UseCase<void, SocialProvider> {
  const ReauthenticateWithProvider(this._repository);
  final AuthRepository _repository;

  @override
  Future<Result<void>> call(SocialProvider params) =>
      _repository.reauthenticateWithProvider(params);
}

class ReauthenticateWithAppleCode implements UseCase<String, NoParams> {
  const ReauthenticateWithAppleCode(this._repository);
  final AuthRepository _repository;

  @override
  Future<Result<String>> call([NoParams params = const NoParams()]) =>
      _repository.reauthenticateWithAppleCode();
}
