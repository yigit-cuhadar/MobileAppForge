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

  /// Deleted and signed out.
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
/// ending to clear its offline copy.
class DeletionUnderway extends ValueNotifier<bool> {
  DeletionUnderway() : super(false);
}

/// One deletion, from the delete page.
class DeleteAccountCubit extends Cubit<DeleteAccountState> {
  DeleteAccountCubit({
    required this._getCurrentUser,
    required this._deleteAccount,
    required this._reauthenticate,
    required this._reauthenticateWithProvider,
    required this._reauthenticateWithAppleCode,
    required this._underway,
  }) : super(const DeleteAccountState(DeleteStatus.idle));

  final GetCurrentUser _getCurrentUser;
  final DeleteUserAccount _deleteAccount;
  final Reauthenticate _reauthenticate;
  final ReauthenticateWithProvider _reauthenticateWithProvider;
  final ReauthenticateWithAppleCode _reauthenticateWithAppleCode;
  final DeletionUnderway _underway;

  /// Whose deletion is begun and not finished ([DeleteAccountState.begun]).
  String? _begunUid;

  /// The Apple code of a call whose answer was lost: sent again, it is
  /// refused if that call used it, and else still revokes the sign-in.
  String? _lostCode;

  /// Deletes, or tries again once a deletion is begun.
  Future<void> delete() async {
    if (state.status case DeleteStatus.deleting || DeleteStatus.done) return;
    _emit(DeleteStatus.deleting);
    await _delete(appleCode: _lostCode);
  }

  /// [status] with what an attempt before left behind.
  void _emit(DeleteStatus status, [Failure? failure]) =>
      emit(DeleteAccountState(status, failure: failure, begun: state.begun));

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
        _emit(state.begun ?? DeleteStatus.idle);
      case Err(:final failure):
        _emit(state.begun ?? DeleteStatus.failed, AppleRevokeFailure(failure));
    }
  }

  Future<void> _delete({String? appleCode}) async {
    final uid = _getCurrentUser()?.id;
    if (_begunUid case final begun? when begun != uid) {
      // Firebase ends the session itself once the account is gone, and the
      // app may have started a guest since, whose data stays.
      _underway.value = false;
      return emit(const DeleteAccountState(DeleteStatus.done));
    }
    if (uid == null) {
      return emit(
        const DeleteAccountState(
          DeleteStatus.failed,
          failure: AuthFailure('nobody signed in'),
        ),
      );
    }
    _underway.value = true;
    final failure = (await _deleteAccount((uid: uid, appleCode: appleCode)))
        .failureOrNull;
    final begun = switch (failure) {
      null => null,
      PartlyDeletedFailure() => DeleteStatus.partlyDeleted,
      DeletionUnknownFailure() => DeleteStatus.unknown,
      _ => state.begun,
    };
    _begunUid = begun == null ? null : uid;
    if (failure is DeletionUnknownFailure) _lostCode = appleCode;
    if (begun == DeleteStatus.partlyDeleted) _lostCode = null;
    if (begun == null) _underway.value = false;
    if (isClosed) return;
    emit(switch (failure) {
      null => const DeleteAccountState(DeleteStatus.done),
      AuthFailure(code: recentLoginRequiredCode) => DeleteAccountState(
        DeleteStatus.needsSignIn,
        begun: begun,
      ),
      _ => DeleteAccountState(
        begun ?? DeleteStatus.failed,
        failure: failure,
        begun: begun,
      ),
    });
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
    _emit(state.begun ?? DeleteStatus.idle);
  }
}
