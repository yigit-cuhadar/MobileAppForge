import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:forge_auth/forge_auth.dart';
import 'package:forge_core/forge_core.dart';

import '../domain/account_repository.dart';
import '../domain/account_usecases.dart';

enum DeleteStatus {
  idle,
  deleting,

  /// The server wants a recent sign-in; the user signs in again with
  /// their password or a linked provider.
  needsSignIn,
  failed,

  /// Data is gone but the sign-in is not; only deleting again is offered.
  partlyDeleted,

  /// The connection was lost, so the account may be deleted or not; only
  /// deleting again, which tells, is offered.
  unknown,

  /// Deleted and signed out. A session that ended by itself during a
  /// deletion begun is taken as this too, whatever ended it: Firebase's SDK
  /// gives the app no reason.
  done,
}

class DeleteAccountState extends Equatable {
  const DeleteAccountState(this.status, {this.failure, this.begun});

  final DeleteStatus status;

  /// Why the last attempt failed, also a failed sign-in on
  /// [DeleteStatus.needsSignIn].
  final Failure? failure;

  /// What an attempt left behind, [DeleteStatus.partlyDeleted] or
  /// [DeleteStatus.unknown], kept through the attempts after it; null when
  /// nothing was deleted.
  final DeleteStatus? begun;

  /// Whether the page may be left: not while deleting, nor once a deletion
  /// is begun and not finished, as [DeletionUnderway] stays true with it
  /// and only the page leads on.
  bool get canLeave => begun == null && status != DeleteStatus.deleting;

  @override
  List<Object?> get props => [status, failure, begun];
}

/// Signing in again with Apple for the code that revokes its sign-in
/// failed, for [cause]. Its codes are not a password's: the page names only
/// being offline and another account, else that deleting failed.
final class AppleRevokeFailure extends Failure {
  const AppleRevokeFailure(Failure cause)
    : super('Apple revocation failed', cause: cause);
}

/// True from the start of a deletion until it ends with the user signed
/// out or nothing deleted. Meanwhile the app should keep the user where
/// they are: a page reacting to their vanished data could write it again.
/// Nor should anything new be asked of Firestore, which the app may be
/// ending to clear its offline copy. One per app: it also keeps the deletion
/// for a page opened again before it ended.
class DeletionUnderway extends ValueNotifier<bool> implements DeletionMemory {
  DeletionUnderway() : super(false);

  @override
  BegunDeletion? begun;

  /// The attempt running now.
  Future<Result<void>>? attempt;

  /// [begun] as the page shows it.
  DeleteStatus? get begunStatus => switch (begun) {
    null => null,
    (uid: _, dataGone: true, lostCode: _) => DeleteStatus.partlyDeleted,
    _ => DeleteStatus.unknown,
  };
}

/// One deletion, from the delete page. Opened again before the deletion
/// ended, it goes on with it where that is.
class DeleteAccountCubit extends Cubit<DeleteAccountState> {
  DeleteAccountCubit({
    required this._getCurrentUser,
    required this._deleteAccount,
    required this._reauthenticate,
    required this._reauthenticateWithProvider,
    required this._reauthenticateWithAppleCode,
    required this._underway,
  }) : super(
         DeleteAccountState(
           _underway.attempt != null
               ? DeleteStatus.deleting
               : _underway.begunStatus ?? DeleteStatus.idle,
           begun: _underway.begunStatus,
         ),
       ) {
    if (_underway.attempt case final attempt?) unawaited(_follow(attempt));
  }

  final GetCurrentUser _getCurrentUser;
  final DeleteUserAccount _deleteAccount;
  final Reauthenticate _reauthenticate;
  final ReauthenticateWithProvider _reauthenticateWithProvider;
  final ReauthenticateWithAppleCode _reauthenticateWithAppleCode;
  final DeletionUnderway _underway;

  /// Deletes, or tries again once a deletion is begun; then with the Apple
  /// code of a call whose answer was lost, which still revokes the sign-in
  /// if that call never arrived, and is refused if that call used it but
  /// left the user: then [DeleteStatus.needsSignIn], for a new code.
  Future<void> delete() async {
    if (state.status case DeleteStatus.deleting || DeleteStatus.done) return;
    _emit(DeleteStatus.deleting);
    await _delete(appleCode: _underway.begun?.lostCode);
  }

  /// [status] with what the attempts so far left behind.
  void _emit(DeleteStatus status, [Failure? failure]) => emit(
    DeleteAccountState(status, failure: failure, begun: _underway.begunStatus),
  );

  /// Signs in again with Apple, then deletes, the server revoking the app's
  /// Apple sign-in with the fresh code first, which the App Store requires.
  /// A closed Apple sheet deletes nothing and says nothing.
  Future<void> deleteWithApple() async {
    if (state.status case DeleteStatus.deleting || DeleteStatus.done) return;
    _emit(DeleteStatus.deleting);
    final code = await _reauthenticateWithAppleCode();
    if (isClosed) return;
    switch (code) {
      case Ok(:final value):
        await _delete(appleCode: value);
      case Err(failure: AuthFailure(code: cancelledCode)):
        _emit(_underway.begunStatus ?? DeleteStatus.idle);
      case Err(:final failure):
        _emit(
          _underway.begunStatus ?? DeleteStatus.failed,
          AppleRevokeFailure(failure),
        );
    }
  }

  Future<void> _delete({String? appleCode}) async {
    final user = _getCurrentUser();
    if (_underway.begun case final begun?
        when user != null && !user.isAnonymous && user.id != begun.uid) {
      // They left the page and signed in to another account, which has no
      // part in the deletion begun.
      _underway
        ..begun = null
        ..value = false;
      return _emit(DeleteStatus.idle);
    }
    _underway.value = true;
    final attempt = _deleteAccount((uid: user?.id, appleCode: appleCode));
    _underway.attempt = attempt;
    await _follow(attempt);
  }

  /// Shows how [attempt] ends, failed if the app's own part in it throws;
  /// closed meanwhile, it still says so to the app.
  Future<void> _follow(Future<Result<void>> attempt) async {
    final failure = (await guard(() => attempt))
        .fold((result) => result.failureOrNull, (thrown) => thrown);
    _underway
      ..attempt = null
      ..value = _underway.begun != null;
    if (isClosed) return;
    switch (failure) {
      case null:
        _emit(DeleteStatus.done);
      case AuthFailure(code: recentLoginRequiredCode):
        _emit(DeleteStatus.needsSignIn);
      default:
        _emit(_underway.begunStatus ?? DeleteStatus.failed, failure);
    }
  }

  /// Signs in again with [password], then deletes.
  Future<void> confirmPassword(String password) => _signInAgain(
    () async => (await _reauthenticate(password)).map((_) => null),
  );

  /// Signs in again with [provider], then deletes; with Apple, its fresh
  /// code revokes the app's Apple sign-in as [deleteWithApple] does. A
  /// closed provider sheet asks again without a failure.
  Future<void> confirmWithProvider(SocialProvider provider) => _signInAgain(
    () async => provider == SocialProvider.apple
        ? await _reauthenticateWithAppleCode()
        : (await _reauthenticateWithProvider(provider)).map((_) => null),
  );

  /// [signIn] gives the Apple code to delete with, if any.
  Future<void> _signInAgain(Future<Result<String?>> Function() signIn) async {
    if (state.status != DeleteStatus.needsSignIn) return;
    _emit(DeleteStatus.deleting);
    final signedIn = await signIn();
    if (isClosed) return;
    switch (signedIn) {
      case Ok(:final value):
        await _delete(appleCode: value);
      case Err(:final failure):
        _emit(
          DeleteStatus.needsSignIn,
          failure is AuthFailure && failure.code == cancelledCode
              ? null
              : failure,
        );
    }
  }

  /// Back from the sign-in prompt without deleting.
  void cancel() {
    if (state.status != DeleteStatus.needsSignIn) return;
    _emit(_underway.begunStatus ?? DeleteStatus.idle);
  }
}
