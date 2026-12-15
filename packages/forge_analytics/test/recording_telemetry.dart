import 'package:forge_core/forge_core.dart';

/// A [Telemetry] that keeps what it is given, in order.
class RecordingTelemetry implements Telemetry {
  final events = <List<Object>>[];
  final screens = <String>[];
  final properties = <String, String?>{};

  /// Every user followed and event logged, in order: `follow:<uid>`,
  /// `event:<name>`.
  final calls = <String>[];

  @override
  Future<Result<void>> follow(String? uid) async {
    calls.add('follow:$uid');
    return const Ok(null);
  }

  @override
  Future<Result<void>> apply(String uid, bool? consent) async => const Ok(null);

  @override
  Future<Result<void>> forget(String uid) async => const Ok(null);

  @override
  Future<void> logEvent(
    String name, [
    Map<String, Object> parameters = const {},
  ]) async {
    calls.add('event:$name');
    events.add([name, parameters]);
  }

  @override
  Future<void> logScreen(String name) async => screens.add(name);

  @override
  Future<void> setUserProperty(String name, String? value) async =>
      properties[name] = value;
}
