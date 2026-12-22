import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart' hide Result;
import 'package:forge_auth/forge_auth.dart';
import 'package:forge_core/forge_core.dart';
import 'package:forge_firebase/forge_firebase.dart';

import '../domain/account_repository.dart';

/// Deletes through the app's callable Cloud Function [function], which
/// removes the user's data and sign-in with admin rights; the client could
/// not delete Storage folders or other devices' data on its own.
///
/// The function takes `{appleCode}` when given one and refuses with these
/// `details.reason` values: `recent-sign-in` (the sign-in is too old),
/// `sign-in-not-deleted` (data went, the sign-in did not),
/// `apple-revoke-failed` (Apple refused; nothing was deleted), with
/// `details.invalidGrant` true when it refused the code itself, and
/// `nothing-deleted` (it failed before that). Called again, it finishes what
/// a call before it left, or answers as done once the sign-in is gone.
class CallableAccountRepository implements AccountRepository {
  const CallableAccountRepository(
    this._functions,
    this._auth,
    this._firestore, {
    required this.function,
    required this.userCollection,
    this.reachWait = const Duration(seconds: 5),
    this.pendingWritesWait = const Duration(seconds: 10),
    this.askAgainAfter = const Duration(seconds: 2),
  });

  final FirebaseFunctions _functions;
  final AuthRepository _auth;
  final FirebaseFirestore _firestore;
  final String function;

  /// Holds each user's own document, `{userCollection}/{uid}`, which they may
  /// read.
  final String userCollection;

  /// How long [reachServer] may take; longer means offline.
  final Duration reachWait;

  /// How long the device's pending writes may take to reach the server;
  /// longer means offline.
  final Duration pendingWritesWait;

  /// How long after a lost answer the function is called again, for the
  /// connection that lost it to come back.
  final Duration askAgainAfter;

  static const _recentSignIn = 'recent-sign-in';
  static const _signInNotDeleted = 'sign-in-not-deleted';
  static const _appleRevokeFailed = 'apple-revoke-failed';

  @override
  Future<Result<void>> reachServer(String uid) => guard(() async {
    try {
      await _firestore
          .collection(userCollection)
          .doc(uid)
          .get(const GetOptions(source: Source.server))
          .timeout(reachWait);
    } on TimeoutException catch (error) {
      throw NetworkFailure('the server was not reached', error);
    } on FirebaseException catch (error) {
      // Any other refusal is the server's own.
      if (mapFirebaseError(error) is NetworkFailure) rethrow;
    }
  }, mapper: mapFirebaseError);

  @override
  Future<Result<void>> deleteAccount({String? appleCode}) => guard(() async {
    // A write queued now would land after the deletion and bring data back.
    try {
      await _firestore.waitForPendingWrites().timeout(pendingWritesWait);
    } on TimeoutException catch (error) {
      throw NetworkFailure('pending writes not sent', error);
    }
    final delete = _functions.httpsCallable(function);
    final data = appleCode == null ? null : {'appleCode': appleCode};
    try {
      await delete.call<void>(data);
    } on FirebaseFunctionsException catch (error) {
      if (!_mayHaveDeleted(error)) rethrow;
      await Future<void>.delayed(askAgainAfter);
      try {
        await delete.call<void>(data);
      } on FirebaseFunctionsException catch (again) {
        final message = again.message ?? again.code;
        throw switch (_mapError(again)) {
          final PartlyDeletedFailure partly => partly,
          // Codes are single use: the lost call spent it, then went on to
          // delete.
          AppleNotRevokedFailure(codeUsed: true) => PartlyDeletedFailure(
            message,
            again,
          ),
          // Any other refusal is about this call, not the lost one.
          _ => DeletionUnknownFailure(message, again),
        };
      }
    }
  }, mapper: _mapError);

  /// Whether the function may have run without answering how it went: it
  /// died or ran out of time, or the connection was lost on the way
  /// (`unknown` on iOS, `unavailable` on Android).
  static bool _mayHaveDeleted(FirebaseFunctionsException error) =>
      _reasonOf(error) == null &&
      const {
        'internal',
        'unknown',
        'unavailable',
        'deadline-exceeded',
      }.contains(error.code);

  /// Not forge_auth's `SignOut`: forge_messaging replaces it with one that
  /// first writes to the user's device document, just deleted.
  @override
  Future<Result<void>> signOut() => _auth.signOut();

  static Object? _reasonOf(FirebaseFunctionsException error) =>
      switch (error.details) {
        {'reason': final Object reason} => reason,
        _ => null,
      };

  static Failure? _mapError(Object error) {
    if (error is! FirebaseFunctionsException) return mapFirebaseError(error);
    return switch ((error.code, _reasonOf(error))) {
      (_, _recentSignIn) => AuthFailure(
        error.message ?? error.code,
        code: recentLoginRequiredCode,
        cause: error,
      ),
      (_, _signInNotDeleted) => PartlyDeletedFailure(
        error.message ?? error.code,
        error,
      ),
      (_, _appleRevokeFailed) => AppleNotRevokedFailure(
        error.message ?? error.code,
        error,
        error.details['invalidGrant'] == true,
      ),
      // Not deployed (404), or deployed without permission to call it.
      ('not-found' || 'permission-denied', _) => DeletionUnavailableFailure(
        error.message ?? error.code,
        error,
      ),
      _ => mapFirebaseError(error),
    };
  }
}
