import 'package:forge_core/forge_core.dart';

import 'model_entry.dart';
import 'model_state.dart';

/// Downloads the files of catalog models, checks them and keeps them on the
/// device. Downloads run in the background and survive the app being
/// suspended; this package only stores files, loading them is up to the
/// caller.
abstract interface class ModelStore {
  /// Loads what earlier launches installed and picks up downloads still
  /// running or paused. Call once at startup, before the first read.
  Future<Result<void>> initialize();

  /// The state of every model the store knows, now and on each change; an
  /// id missing from the map is [NotInstalled].
  Stream<Map<String, ModelState>> watch();

  /// Starts downloading [entry]; resumes it when paused, does nothing when
  /// it is downloading or installed. Returns once the download is queued;
  /// follow it with [watch].
  Future<Result<void>> download(ModelEntry entry);

  /// Fails with a [ValidationFailure], and pauses nothing, when the model is
  /// not downloading or a file's server cannot resume it.
  Future<Result<void>> pause(String id);

  /// Fails with a [ValidationFailure] when the model is not paused.
  Future<Result<void>> resume(String id);

  /// Stops a download and drops what it fetched.
  Future<Result<void>> cancel(String id);

  /// Removes a model's files, whatever its state.
  Future<Result<void>> delete(String id);

  /// Disk the installed models take; downloads in progress are not counted.
  Future<Result<int>> usedBytes();

  /// Where the installed model's file is, else null.
  String? pathOf(String id);
}
