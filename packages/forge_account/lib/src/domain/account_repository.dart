import 'package:forge_core/forge_core.dart';

/// [AuthFailure.code] when the server wants a recent sign-in before it
/// deletes an account; the user enters their password (`forge_auth`'s
/// `Reauthenticate`) and tries again. Firebase's own code for the same rule.
const recentLoginRequiredCode = 'requires-recent-login';

/// The server cannot delete accounts: the deletion function is not
/// deployed or cannot be called. Nothing was deleted.
final class DeletionUnavailableFailure extends Failure {
  const DeletionUnavailableFailure([
    super.message = 'the deletion function cannot be called',
    Object? cause,
  ]) : super(cause: cause);
}

/// The server deleted data but not the sign-in, the last to go; deleting
/// again finishes it. Until then the user must not carry on with the
/// account.
final class PartlyDeletedFailure extends Failure {
  const PartlyDeletedFailure([
    super.message = 'sign-in not deleted',
    Object? cause,
  ]) : super(cause: cause);
}

/// The server's answers were lost, so nobody here can tell whether it
/// deleted the account; deleting again tells. Until then nothing may be
/// sent for the user, nor anything of theirs cleared from the device.
final class DeletionUnknownFailure extends Failure {
  const DeletionUnknownFailure([
    super.message = 'the answer to the deletion was lost',
    Object? cause,
  ]) : super(cause: cause);
}

/// The server could not revoke the app's Apple sign-in at Apple, so this
/// call deleted nothing; deleting again with a fresh Apple code may succeed.
final class AppleNotRevokedFailure extends Failure {
  const AppleNotRevokedFailure([
    super.message = 'Apple sign-in not revoked',
    Object? cause,
    this.codeUsed = false,
  ]) : super(cause: cause);

  /// Apple refused the code itself: used before, or expired. Of a code sent
  /// in a call whose answer was lost, it says that call got past Apple.
  final bool codeUsed;
}

/// The signed-in user's account on the server.
abstract interface class AccountRepository {
  /// Fails with [NetworkFailure] when the server cannot be reached, by one
  /// read of [uid]'s own document. For before the first [deleteAccount]: a
  /// call that never left cannot be told from one whose answer was lost.
  Future<Result<void>> reachServer(String uid);

  /// Sends this device's pending writes first, failing with
  /// [NetworkFailure] when they cannot go (offline) and nothing was asked;
  /// then deletes the signed-in user's stored data and sign-in, guests
  /// included. With an [appleCode] (`forge_auth`'s
  /// `ReauthenticateWithAppleCode`) the server first revokes the app's
  /// Apple sign-in with it. When the server's answer is lost, asks once
  /// more, and fails with [DeletionUnknownFailure] unless that says how it
  /// went. Else fails with [DeletionUnavailableFailure] while the server
  /// cannot, [recentLoginRequiredCode] when the sign-in is too old,
  /// [AppleNotRevokedFailure] when Apple refused and [PartlyDeletedFailure]
  /// when it did not finish.
  Future<Result<void>> deleteAccount({String? appleCode});

  /// Ends the session on this device, with all `forge_auth` remembers of
  /// it (the chosen Google account, the password).
  Future<Result<void>> signOut();
}

/// What this device keeps or sends for a user outside the server; the
/// app's own.
abstract interface class LocalAccountData {
  /// Stops sending [uid]'s data from this device, so nothing reaches the
  /// server after it deleted their account.
  Future<void> holdWrites(String uid);

  /// Undoes [holdWrites]: the account was not deleted.
  Future<void> releaseWrites(String uid);

  /// Removes it, once the server deleted the account.
  Future<Result<void>> clear(String uid);
}

/// The app's analytics event for a deleted account.
abstract interface class AccountEvents {
  /// Logged once the server has deleted the data, before collection for
  /// the user stops.
  Future<void> accountDelete();
}
