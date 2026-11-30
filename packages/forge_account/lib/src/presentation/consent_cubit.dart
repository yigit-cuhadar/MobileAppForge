import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:forge_auth/forge_auth.dart';
import 'package:forge_core/forge_core.dart';

import '../domain/account_usecases.dart';
import '../domain/consent_repository.dart';

class ConsentState extends Equatable {
  const ConsentState({
    required this.collectUnanswered,
    this.uid,
    this.stored,
    this.failure,
  });

  /// Whether a user who never answered is collected for: the app's
  /// `collectUnanswered`, as given to `initFirebase`.
  final bool collectUnanswered;

  /// Whose answer [stored] is; null until read.
  final String? uid;

  /// The signed-in user's answer as last read; null until read.
  final StoredConsent? stored;

  /// Set when the last answer could not be saved.
  final Failure? failure;

  bool get loaded => stored != null;

  /// Whether the user shares usage data: their answer, or
  /// [collectUnanswered] when they never gave one.
  bool get sharing => stored?.consent ?? collectUnanswered;

  @override
  List<Object?> get props => [collectUnanswered, uid, stored, failure];
}

/// App-wide: follows the signed-in user's analytics consent, guests
/// included, and applies it to collection; a user who never answered shows
/// and is collected as [collectUnanswered] says. Collection
/// is per user: from a user change until the new user's answer is read it
/// is off, and it stays off when that read fails. While an account is being
/// deleted its consent is not followed: the server deleting the user's
/// document would read as no answer and turn collection back on for the
/// deleted user.
class ConsentCubit extends Cubit<ConsentState> {
  ConsentCubit({
    required WatchAuthUser watchAuthUser,
    required this._getCurrentUser,
    required this._deletionUnderway,
    required this._watchConsent,
    required this._saveConsent,
    required this._followUser,
    required this._applyConsent,
    required this._collectUnanswered,
  }) : super(ConsentState(collectUnanswered: _collectUnanswered)) {
    _userSubscription = watchAuthUser()
        .map((user) => user?.id)
        .distinct()
        .listen(_onUser);
    _deletionUnderway.addListener(_onDeletion);
  }

  final GetCurrentUser _getCurrentUser;
  final ValueListenable<bool> _deletionUnderway;
  final WatchAnalyticsConsent _watchConsent;
  final SaveAnalyticsConsent _saveConsent;
  final FollowAnalyticsUser _followUser;
  final ApplyAnalyticsConsent _applyConsent;
  final bool _collectUnanswered;
  late final StreamSubscription<String?> _userSubscription;
  StreamSubscription<StoredConsent>? _consentSubscription;
  String? _uid;

  void _onUser(String? uid) {
    _uid = uid;
    _stop();
    // Runs before any answer below is applied.
    unawaited(_log(_followUser(uid)));
    _watch();
  }

  void _onDeletion() {
    if (_deletionUnderway.value) return _stop();
    // Deleted and signed out: the next user comes through the user stream.
    if (_getCurrentUser()?.id == _uid) _watch();
  }

  void _stop() {
    unawaited(_consentSubscription?.cancel());
    _consentSubscription = null;
    // Never show the previous user's answer.
    final empty = ConsentState(collectUnanswered: _collectUnanswered);
    if (state != empty) emit(empty);
  }

  void _watch() {
    final uid = _uid;
    if (uid == null || _deletionUnderway.value) return;
    _consentSubscription = _watchConsent(uid).listen(
      (stored) {
        emit(
          ConsentState(
            collectUnanswered: _collectUnanswered,
            uid: uid,
            stored: stored,
          ),
        );
        // A cached copy without an answer may predate a no given on
        // another device, so it changes nothing yet.
        if (stored.consent == null && !stored.fromServer) return;
        unawaited(_log(_applyConsent((uid: uid, consent: stored.consent))));
      },
      // The repository logs it; collection stays as it is.
      onError: (Object _) {},
    );
  }

  static Future<void> _log(Future<Result<void>> applying) async {
    if ((await applying).failureOrNull case final failure?) {
      Log.e('consent', 'not applied: ${failure.message}');
    }
  }

  /// For the user the switch showed ([ConsentState.uid]); dropped once
  /// another user is signed in. Applied through the consent stream, which Firestore's local cache
  /// answers at once; only a failure is emitted here.
  Future<void> answer(bool consent) async {
    final uid = _uid;
    // The session changed while the switch was shown.
    if (uid == null || uid != state.uid) return;
    final result = await _saveConsent((uid: uid, consent: consent));
    if (result.failureOrNull case final failure? when !isClosed) {
      emit(
        ConsentState(
          collectUnanswered: _collectUnanswered,
          uid: state.uid,
          stored: state.stored,
          failure: failure,
        ),
      );
    }
  }

  @override
  Future<void> close() async {
    _deletionUnderway.removeListener(_onDeletion);
    await _userSubscription.cancel();
    await _consentSubscription?.cancel();
    return super.close();
  }
}
