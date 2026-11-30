import 'package:forge_account/forge_account.dart';
import 'package:forge_core/forge_core.dart';

/// The deleted-account event, logged through [Telemetry].
class TelemetryAccountEvents implements AccountEvents {
  const TelemetryAccountEvents(this._telemetry);

  final Telemetry _telemetry;

  @override
  Future<void> accountDelete() => _telemetry.logEvent('account_delete');
}
