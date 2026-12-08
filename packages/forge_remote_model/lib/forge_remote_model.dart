/// A model file (a classifier, say) released without an app update: the
/// release is a Remote Config value the app reads ([ModelRelease.parse]),
/// its file is in Cloud Storage, and [RemoteModelRepository] downloads it,
/// checks its SHA-256 and keeps it on the device in place of the model the
/// app ships. A release taken away (an empty value) goes back to the app's
/// own model, so a bad model is rolled back from the console too.
///
/// The file's format is the app's business; the package only moves it.
/// Storage rules must let the app's users read the release's path.
library;

export 'src/data/cached_remote_model_repository.dart';
export 'src/data/model_files.dart';
export 'src/domain/remote_model.dart';
export 'src/domain/remote_model_repository.dart';
