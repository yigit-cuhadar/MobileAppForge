import 'package:forge_core/forge_core.dart';

import 'account_repository.dart';
import 'consent_repository.dart';
import 'sync_repository.dart';

typedef ConsentAnswer = ({String uid, bool consent});

/// A user's stored answer as collection applies it: null when they never
/// answered, which collects.
typedef StoredConsentAnswer = ({String uid, bool? consent});

/// The signed-in user, null when nobody is, whose account to delete, and the
/// Apple code to revoke their Apple sign-in with, if they have one.
typedef AccountDeletion = ({String? uid, String? appleCode});

/// A deletion begun and not known to be finished: whose, whether data is
/// known to be gone, and, while it is not, the Apple code of the call whose
/// answer was lost.
typedef BegunDeletion = ({String uid, bool dataGone, String? lostCode});

/// Keeps the deletion begun while the app runs, whatever becomes of the page
/// it was begun on.
abstract interface class DeletionMemory {
  abstract BegunDeletion? begun;
}

class WatchAnalyticsConsent {
  const WatchAnalyticsConsent(this._repository);
  final ConsentRepository _repository;

  Stream<StoredConsent> call(String uid) => _repository.watchConsent(uid);
}

class SaveAnalyticsConsent implements UseCase<void, ConsentAnswer> {
  const SaveAnalyticsConsent(this._repository);
  final ConsentRepository _repository;

  @override
  Future<Result<void>> call(ConsentAnswer params) =>
      _repository.saveConsent(params.uid, params.consent);
}

/// Whether this device's writes are all on the server; see
/// [SyncRepository.watchBackedUp].
class WatchBackedUp {
  const WatchBackedUp(this._repository);
  final SyncRepository _repository;

  Stream<bool> call() => _repository.watchBackedUp();
}

/// Points collection at the signed-in user (null: nobody); off until
/// [ApplyAnalyticsConsent] gives their answer.
class FollowAnalyticsUser implements UseCase<void, String?> {
  const FollowAnalyticsUser(this._telemetry);
  final Telemetry _telemetry;

  @override
  Future<Result<void>> call(String? params) => _telemetry.follow(params);
}

class ApplyAnalyticsConsent implements UseCase<void, StoredConsentAnswer> {
  const ApplyAnalyticsConsent(this._telemetry);
  final Telemetry _telemetry;

  @override
  Future<Result<void>> call(StoredConsentAnswer params) =>
      _telemetry.apply(params.uid, params.consent);
}

/// Holds this device's writes for the user, so none lands after the server
/// deleted their data, and releases them if the deletion did not happen, as
/// when the device is offline from the start. Then deletes the account on
/// the server, then, still signed in so nothing of the next user is
/// touched, what this device keeps of them, and only then signs out.
/// [AccountEvents.accountDelete] is logged once the server has deleted the
/// data, before collection for the user stops.
///
/// Once the server has deleted data the device is cleared even if the
/// sign-in is left ([PartlyDeletedFailure], returned, without signing
/// out, so the user can delete again). While nobody can tell what the server
/// did ([DeletionUnknownFailure]) nothing is cleared. After either the
/// writes stay held and only deleting again leads on: that finishes, needs a
/// recent sign-in, or fails with one of the two again, whatever refused it,
/// for a refusal says nothing of the deletion begun before. Except of the
/// lost call's Apple code: the server uses a code only while the user
/// exists, so its refusal as used asks for a new one
/// ([recentLoginRequiredCode]). A local leftover is logged, not reported:
/// the account is gone.
///
/// Firebase ends the session of a deleted user itself, and the app may have
/// started a guest since. Deleting again then clears the device of the user
/// the deletion was begun for, if it was not yet, and asks the server
/// nothing. The guest is signed out after it, as clearing may take what they
/// have here too, and the app starts anew on a change of user.
class DeleteUserAccount implements UseCase<void, AccountDeletion> {
  const DeleteUserAccount(
    this._repository,
    this._local,
    this._telemetry,
    this._events,
    this._memory,
  );
  final AccountRepository _repository;
  final LocalAccountData _local;
  final Telemetry _telemetry;
  final AccountEvents _events;
  final DeletionMemory _memory;

  @override
  Future<Result<void>> call(AccountDeletion params) async {
    final uid = params.uid;
    final begun = _memory.begun;
    if (begun != null && begun.uid != uid) {
      if (!begun.dataGone) {
        await _clearDevice(begun.uid);
        if (uid != null) _logLeftover(await _repository.signOut());
      }
      _memory.begun = null;
      return const Ok(null);
    }
    if (uid == null) return const Err(AuthFailure('nobody signed in'));
    await _local.holdWrites(uid);
    // Once begun, only the server's answer leads on, so nothing is asked
    // before it.
    final reached = begun == null
        ? await _repository.reachServer(uid)
        : const Ok<void>(null);
    final deleted = reached.isOk
        ? await _repository.deleteAccount(appleCode: params.appleCode)
        : reached;
    final failure = _sinceBegun(begun, deleted.failureOrNull, params);
    switch (failure) {
      case null:
        break;
      case PartlyDeletedFailure():
        // Cleared by the attempt that found the data gone.
        if (begun?.dataGone ?? false) return Err(failure);
      case DeletionUnknownFailure():
        _memory.begun = (uid: uid, dataGone: false, lostCode: params.appleCode);
        return Err(failure);
      default:
        if (begun == null) await _local.releaseWrites(uid);
        return Err(failure);
    }
    // Before the app's own clean-up, which may throw.
    _memory.begun = (uid: uid, dataGone: true, lostCode: null);
    await _clearDevice(uid);
    if (failure != null) return Err(failure);
    _logLeftover(await _repository.signOut());
    _memory.begun = null;
    return const Ok(null);
  }

  Future<void> _clearDevice(String uid) async {
    await _events.accountDelete();
    for (final cleanup in [_local.clear(uid), _telemetry.forget(uid)]) {
      _logLeftover(await cleanup);
    }
  }

  /// What [failure] of this attempt leaves the deletion [begun] before at.
  static Failure? _sinceBegun(
    BegunDeletion? begun,
    Failure? failure,
    AccountDeletion params,
  ) {
    if (failure == null || begun == null) return failure;
    return switch (failure) {
      PartlyDeletedFailure() ||
      AuthFailure(code: recentLoginRequiredCode) => failure,
      _ when begun.dataGone => PartlyDeletedFailure(failure.message, failure),
      DeletionUnknownFailure() => failure,
      AppleNotRevokedFailure(codeUsed: true)
          when params.appleCode == begun.lostCode =>
        AuthFailure(
          failure.message,
          code: recentLoginRequiredCode,
          cause: failure,
        ),
      _ => DeletionUnknownFailure(failure.message, failure),
    };
  }

  static void _logLeftover(Result<void> result) {
    if (result.failureOrNull case final failure?) {
      Log.e('account', 'left after deletion: ${failure.message}');
    }
  }
}
