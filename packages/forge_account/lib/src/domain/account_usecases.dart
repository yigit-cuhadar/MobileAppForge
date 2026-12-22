import 'package:forge_core/forge_core.dart';

import 'account_repository.dart';
import 'consent_repository.dart';
import 'sync_repository.dart';

typedef ConsentAnswer = ({String uid, bool consent});

/// A user's stored answer as collection applies it: null when they never
/// answered, which collects.
typedef StoredConsentAnswer = ({String uid, bool? consent});

/// Whose account to delete, and the Apple code to revoke their Apple
/// sign-in with, if they have one.
typedef AccountDeletion = ({String uid, String? appleCode});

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
/// for a refusal says nothing of the deletion begun before. A local
/// leftover is logged, not reported: the account is gone.
class DeleteUserAccount implements UseCase<void, AccountDeletion> {
  DeleteUserAccount(
    this._repository,
    this._local,
    this._telemetry,
    this._events,
  );
  final AccountRepository _repository;
  final LocalAccountData _local;
  final Telemetry _telemetry;
  final AccountEvents _events;

  /// A deletion begun and not known to be finished: whose, whether data is
  /// known to be gone, and, while it is not, the Apple code of the call
  /// whose answer was lost.
  ({String uid, bool dataGone, String? appleCode})? _begun;

  @override
  Future<Result<void>> call(AccountDeletion params) async {
    final uid = params.uid;
    final begun = _begun?.uid == uid ? _begun : null;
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
        _begun = (uid: uid, dataGone: false, appleCode: params.appleCode);
        return Err(failure);
      default:
        if (begun == null) await _local.releaseWrites(uid);
        return Err(failure);
    }
    await _events.accountDelete();
    for (final cleanup in [_local.clear(uid), _telemetry.forget(uid)]) {
      _logLeftover(await cleanup);
    }
    if (failure != null) {
      _begun = (uid: uid, dataGone: true, appleCode: null);
      return Err(failure);
    }
    _logLeftover(await _repository.signOut());
    return const Ok(null);
  }

  /// What [failure] of this attempt leaves the deletion [begun] before at.
  static Failure? _sinceBegun(
    ({String uid, bool dataGone, String? appleCode})? begun,
    Failure? failure,
    AccountDeletion params,
  ) {
    if (failure == null || begun == null) return failure;
    return switch (failure) {
      PartlyDeletedFailure() ||
      AuthFailure(code: recentLoginRequiredCode) => failure,
      _ when begun.dataGone => PartlyDeletedFailure(failure.message, failure),
      // The lost call spent its code, then went on to delete.
      AppleNotRevokedFailure(codeUsed: true)
          when params.appleCode == begun.appleCode =>
        PartlyDeletedFailure(failure.message, failure),
      DeletionUnknownFailure() => failure,
      _ => DeletionUnknownFailure(failure.message, failure),
    };
  }

  static void _logLeftover(Result<void> result) {
    if (result.failureOrNull case final failure?) {
      Log.e('account', 'left after deletion: ${failure.message}');
    }
  }
}
