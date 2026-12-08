import 'package:forge_core/forge_core.dart';

/// A mark that lives exactly as long as the app's install: deleting the
/// app removes it, unlike the Keychain where Firebase keeps its user on
/// iOS and macOS.
abstract interface class InstallMarker {
  Future<Result<bool>> isMarked();
  Future<Result<void>> mark();
}
