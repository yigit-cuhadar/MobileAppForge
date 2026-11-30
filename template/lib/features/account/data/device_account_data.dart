import 'package:forge_account/forge_account.dart';
import 'package:forge_core/forge_core.dart';

/// What this device keeps of a user outside Firestore: nothing yet. A
/// feature that keeps or sends a user's data on the device (files, a queue,
/// scheduled notifications) holds, releases and clears it here.
class DeviceAccountData implements LocalAccountData {
  const DeviceAccountData();

  @override
  Future<void> holdWrites(String uid) async {}

  @override
  Future<void> releaseWrites(String uid) async {}

  @override
  Future<Result<void>> clear(String uid) async => const Ok(null);
}
