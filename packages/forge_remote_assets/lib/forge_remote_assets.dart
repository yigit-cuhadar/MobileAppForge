/// Files an app downloads instead of bundling them (sounds, images): a
/// catalog file in Cloud Storage names them, the app reads it through
/// [RemoteAssetRepository.catalog] and turns its entries into
/// [RemoteAsset]s, then [RemoteAssetRepository.ensure]s the ones it needs.
/// Each is downloaded once, checked against its SHA-256 and kept in
/// Application Support, so it plays offline from
/// [RemoteAssetRepository.localPath] for good.
///
/// The catalog's format is the app's business; the package only keeps its
/// last good copy and returns it at once, refreshing it in the background
/// for the next call. Paths are content-addressed: a changed file is
/// published under a new path, and only the catalog changes in place.
///
/// ## Wiring
///
/// No module. The app registers a [CachedRemoteAssetRepository] on
/// `StorageAssetFiles(FirebaseStorage.instance)` and forge_device's
/// `BackupExclusion`, with a folder name of its own, as a lazy singleton
/// (one per folder: it shares downloads and catalog fetches between
/// calls). It calls [RemoteAssetRepository.prune] with every asset its
/// current catalog names. Storage rules must let the app's users read the
/// catalog and the assets' paths.
///
/// The first launch has no kept catalog and waits for the fetch. Storage
/// runs it as a download, so it retries for `maxDownloadRetryTime`
/// (10 minutes by default) before it fails, as the asset downloads do.
/// For a loading screen that answers offline, the app shortens it at
/// startup (`FirebaseStorage.setMaxDownloadRetryTime`), and
/// `setMaxOperationRetryTime` for Storage's other calls.
///
/// ## Playing the files
///
/// A file at [RemoteAssetRepository.localPath] is never rewritten in
/// place: its name is its content's hash. It goes away only through
/// [RemoteAssetRepository.prune], so `prune` is never called with a file
/// that may be playing left out of `keep`.
///
/// ## Backup
///
/// The files can be downloaded again, so they stay out of the device's
/// backup. On iOS the repository marks its folder excluded each launch.
/// Android has no per-folder flag: the folder is under the app's files
/// directory (`Context.getFilesDir()`), and the app leaves it out in its
/// backup rules with `<exclude domain="file" path="<folder>/"/>`, in the
/// `<cloud-backup>` section of `android:dataExtractionRules` (Android 12
/// and later) and in `android:fullBackupContent` (Android 11 and earlier).
library;

export 'src/data/asset_files.dart';
export 'src/data/cached_remote_asset_repository.dart';
export 'src/domain/remote_asset.dart';
export 'src/domain/remote_asset_repository.dart';
