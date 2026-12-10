import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:forge_core/forge_core.dart';

import '../domain/app_gate_status.dart';
import '../domain/app_gate_usecases.dart';

final class AppGateState extends Equatable {
  const AppGateState({this.status = const AppOpen(), this.retrying = false});

  final AppGateStatus status;

  /// Maintenance's Retry is fetching the rules.
  final bool retrying;

  @override
  List<Object?> get props => [status, retrying];
}

/// Whether the app may be used. Registered as a singleton; [AppGate] shows
/// it. Starts open, so nothing is closed by a check that cannot run. The
/// offer of a recommended version comes at most once per launch.
///
/// One fetch runs at a time: a call while one is in flight waits for it
/// instead of starting another. A resume within [resumeFetchGap] of the
/// last fetch fetches nothing, so the server does not throttle the
/// Retry that needs it; Retry always fetches.
class AppGateCubit extends Cubit<AppGateState> {
  AppGateCubit({
    required this._check,
    required this._refresh,
    required this._dismissUpdate,
    required this._openStore,
    this._now = DateTime.now,
  }) : super(const AppGateState());

  final CheckAppGate _check;
  final RefreshAppGate _refresh;
  final DismissUpdate _dismissUpdate;
  final OpenStore _openStore;
  final DateTime Function() _now;

  /// Remote Config throttles a client that fetches too often; a switch to
  /// maintenance can wait this long to show on a resume.
  static const resumeFetchGap = Duration(minutes: 5);

  /// The fetch in flight.
  Future<void>? _fetching;

  /// When the last fetch started, whether or not it succeeded.
  DateTime? _fetchedAt;

  /// Bumped by every change of status, so a check that started earlier
  /// does not overwrite it.
  int _turn = 0;

  /// The offer of an update was made this launch.
  bool _offered = false;

  /// Checks the rules the last launch fetched, without the network, then
  /// fetches them in the background. Await it before `runApp`, so the
  /// first frame shows the right thing.
  Future<void> start() async {
    await _checkNow();
    unawaited(resumed());
  }

  /// Fetches the rules and checks again, unless the last fetch was less
  /// than [resumeFetchGap] ago. A failed fetch keeps the last rules.
  Future<void> resumed() async {
    final last = _fetchedAt;
    if (_fetching == null &&
        last != null &&
        _now().difference(last) < resumeFetchGap) {
      return;
    }
    await _fetch();
    await _checkNow();
  }

  /// Maintenance's Retry.
  Future<void> retry() async {
    if (state.retrying) return;
    emit(AppGateState(status: state.status, retrying: true));
    await _fetch();
    await _checkNow();
    if (state.retrying) emit(AppGateState(status: state.status));
  }

  /// Closes the offer of the recommended version for good, until another
  /// one is recommended.
  Future<void> dismissUpdate() async {
    if (state.status case UpdateRecommended(:final version)) {
      _turn++;
      emit(const AppGateState());
      await _dismissUpdate(version);
    }
  }

  /// Opens the store. From the offer of an update, closes it for this
  /// launch only.
  Future<void> openStore() async {
    if (state.status is UpdateRecommended) {
      _turn++;
      emit(const AppGateState());
    }
    await _openStore();
  }

  Future<void> _fetch() => _fetching ??= () async {
    _fetchedAt = _now();
    await _refresh();
  }().whenComplete(() => _fetching = null);

  Future<void> _checkNow() async {
    final turn = ++_turn;
    var status = await _check();
    if (turn != _turn || isClosed) return;
    if (status is UpdateRecommended) {
      if (_offered && state.status is! UpdateRecommended) {
        status = const AppOpen();
      }
      _offered = true;
    }
    emit(AppGateState(status: status, retrying: state.retrying));
  }
}
