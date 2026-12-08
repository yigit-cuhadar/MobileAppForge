import 'package:forge_core/forge_core.dart';

import 'remote_model.dart';

/// The one downloaded model the app uses in place of its own.
abstract interface class RemoteModelRepository {
  /// The model kept on the device; null when the app uses its own.
  Future<Result<RemoteModel?>> current();

  /// Brings the device in line with [release]: the kept model when it is
  /// that release already; else downloads its file, checks its SHA-256 and
  /// keeps it in place of any other (a mismatch is a [ValidationFailure]).
  /// A null release deletes the kept model, and gives null. On a failure
  /// the model kept before stays.
  Future<Result<RemoteModel?>> update(ModelRelease? release);
}
