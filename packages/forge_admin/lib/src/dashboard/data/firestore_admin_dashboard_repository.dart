import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart' hide Result;
import 'package:forge_core/forge_core.dart';
import 'package:forge_firebase/forge_firebase.dart';

import '../dashboard_setup.dart';
import '../domain/admin_dashboard_repository.dart';
import '../domain/dashboard.dart';
import 'dashboard_maps.dart';

/// Reads [DashboardSetup.collection], which only admins may read, and
/// calls the admin-only range, refresh and billing callables
/// (forge_functions' `dashboard`).
class FirestoreAdminDashboardRepository implements AdminDashboardRepository {
  FirestoreAdminDashboardRepository(
    this._firestore,
    this._functions,
    this._setup,
  ) : _maps = DashboardMaps(_setup);

  final FirebaseFirestore _firestore;
  final FirebaseFunctions _functions;
  final DashboardSetup _setup;
  final DashboardMaps _maps;

  /// The functions' own timeouts; the client's default is one minute.
  static const _rangeTimeout = Duration(seconds: 300);
  static const _refreshTimeout = Duration(seconds: 540);

  /// `details.reason` values of the functions' refusals.
  static const _notAdmin = 'not-admin';
  static const _invalidInput = 'invalid-input';
  static const _noData = 'no-data';

  @override
  Future<Result<DashboardData>> load() => guard(() async {
    final docs = {
      for (final doc
          in (await _firestore.collection(_setup.collection).get()).docs)
        doc.id: doc.data(),
    };
    return DashboardData(
      status: _parse(docs['status'], DashboardMaps.status),
      reports: {
        for (final preset in DashboardPreset.values)
          preset: ?_parse(docs['p${preset.days}'], _maps.report),
      },
      retention: _parse(docs['retention'], DashboardMaps.retention),
      revenue: _parse(docs['revenue'], DashboardMaps.revenue),
    );
  }, mapper: mapFirebaseError);

  @override
  Future<Result<Report>> report(DayRange range) => guard(() async {
    final result = await _functions
        .httpsCallable(
          _setup.rangeFunction,
          options: HttpsCallableOptions(timeout: _rangeTimeout),
        )
        .call<Object?>({
          'from': DashboardMaps.dayString(range.from),
          'to': DashboardMaps.dayString(range.to),
        });
    final data = result.data;
    if (data is! Map) throw UnknownFailure('unexpected result: $data');
    return _maps.report(data);
  }, mapper: _mapError);

  @override
  Future<Result<DashboardStatus>> refresh() => guard(() async {
    final result = await _functions
        .httpsCallable(
          _setup.refreshFunction,
          options: HttpsCallableOptions(timeout: _refreshTimeout),
        )
        .call<Object?>();
    final data = result.data;
    if (data is! Map) throw UnknownFailure('unexpected result: $data');
    return DashboardMaps.status(data);
  }, mapper: _mapError);

  @override
  Future<Result<List<BillingEvent>>> billing() => guard(() async {
    final result = await _functions
        .httpsCallable(_setup.billingFunction!)
        .call<Object?>();
    final data = result.data;
    if (data is! Map) throw UnknownFailure('unexpected result: $data');
    return DashboardMaps.billing(data);
  }, mapper: _mapError);

  static T? _parse<T>(
    Map<String, Object?>? data,
    T Function(Map<Object?, Object?>) parse,
  ) => data == null ? null : parse(data);

  static Failure? _mapError(Object error) {
    if (error is! FirebaseFunctionsException) return mapFirebaseError(error);
    final message = error.message ?? error.code;
    final details = error.details;
    return switch (details is Map ? details['reason'] : null) {
      _notAdmin => PermissionFailure(message, error),
      _invalidInput => ValidationFailure(message),
      _noData => DashboardNoDataFailure(message),
      _ => mapFirebaseError(error),
    };
  }
}
