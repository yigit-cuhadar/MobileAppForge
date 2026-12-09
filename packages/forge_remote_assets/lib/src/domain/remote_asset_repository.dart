import 'package:forge_core/forge_core.dart';

import 'remote_asset.dart';

/// Files from Cloud Storage kept on the device, and the catalog naming
/// them.
abstract interface class RemoteAssetRepository {
  /// The text of the catalog file at [path]. The copy kept on the device
  /// when there is one, at once, while a fresh copy is fetched and kept in
  /// the background: the next call returns it. A failed refresh changes
  /// nothing. With no copy kept, it is fetched and kept, a failure if that
  /// fails.
  Future<Result<String>> catalog(String path);

  /// The absolute path of [asset]'s file when it is on the device, whole
  /// and checked; else null.
  Future<Result<String?>> localPath(RemoteAsset asset);

  /// Brings [assets] onto the device: downloads those missing, a few at a
  /// time, and checks each against its SHA-256 (a mismatch is a
  /// [ValidationFailure]). Emits progress, then closes once all are there.
  /// A file that fails does not stop the others; the stream then ends
  /// with the first [Failure] as its error, and a later call downloads
  /// only what is still missing. A file another call is downloading is
  /// joined, not downloaded again. Cancelling the subscription stops the
  /// downloads no other call is waiting for.
  Stream<AssetProgress> ensure(List<RemoteAsset> assets);

  /// Deletes every file on the device that is not one of [keep]; the kept
  /// catalogs and downloads under way stay.
  Future<Result<void>> prune(Set<RemoteAsset> keep);
}
