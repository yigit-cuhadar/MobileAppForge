import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../domain/account_usecases.dart';

enum SyncStatus { checking, backedUp, waiting }

/// Whether this device's writes are on the server. Asks nothing while an
/// account is being deleted: the page showing it stays under the delete
/// page, and on iOS a call to Firestore while the app ends it, to clear the
/// deleted user's offline copy, crashes the app.
class SyncStatusCubit extends Cubit<SyncStatus> {
  SyncStatusCubit({
    required this._watchBackedUp,
    required this._deletionUnderway,
  }) : super(SyncStatus.checking) {
    _deletionUnderway.addListener(_onDeletion);
    _onDeletion();
  }

  final WatchBackedUp _watchBackedUp;
  final ValueListenable<bool> _deletionUnderway;
  StreamSubscription<bool>? _subscription;

  void _onDeletion() {
    unawaited(_subscription?.cancel());
    _subscription = null;
    if (_deletionUnderway.value) return emit(SyncStatus.checking);
    _subscription = _watchBackedUp().listen(
      (backedUp) => emit(backedUp ? SyncStatus.backedUp : SyncStatus.waiting),
    );
  }

  @override
  Future<void> close() async {
    _deletionUnderway.removeListener(_onDeletion);
    await _subscription?.cancel();
    return super.close();
  }
}
