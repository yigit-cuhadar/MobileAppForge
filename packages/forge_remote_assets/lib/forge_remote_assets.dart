/// Files an app downloads instead of bundling them (sounds, images): a
/// catalog file in Cloud Storage names them, the app reads it through
/// [RemoteAssetRepository.catalog] and turns its entries into
/// [RemoteAsset]s, then [RemoteAssetRepository.ensure]s the ones it needs.
/// Each is downloaded once, checked against its SHA-256 and kept in
/// Application Support, so it plays offline from
/// [RemoteAssetRepository.localPath] for good.
///
/// The catalog's format is the app's business; the package only keeps its
/// last good copy. Paths are content-addressed: a changed file is published
/// under a new path, and only the catalog changes in place.
///
/// ## Wiring
///
/// No module. The app registers a [CachedRemoteAssetRepository] on
/// `StorageAssetFiles(FirebaseStorage.instance)` with a folder name of its
/// own as a lazy singleton (one per folder: it shares downloads between
/// calls), and calls [RemoteAssetRepository.prune] with
/// every asset its current catalog names. Storage rules must let the app's
/// users read the catalog and the assets' paths.
library;

export 'src/data/asset_files.dart';
export 'src/data/cached_remote_asset_repository.dart';
export 'src/domain/remote_asset.dart';
export 'src/domain/remote_asset_repository.dart';
