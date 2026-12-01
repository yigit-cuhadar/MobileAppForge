/// Downloads catalog models (GGUF or LiteRT-LM files of 0.5 to 5 GB, as
/// Hugging Face hosts them), checks their sha256 and keeps them on the
/// device. Loading them is up to the caller; this package only stores files.
///
/// Register `ModelStoreModule()` (app tests register a [FakeModelStore] instead) and await `sl<ModelStore>().initialize()`
/// once at startup. The app keeps its catalog as a JSON list (for instance
/// in Remote Config) and reads it with [parseCatalog], which drops bad
/// entries one by one and names them. [fitOf] says whether a model suits the
/// device, given the memory and free disk the app measured: this package
/// cannot measure the disk, as no dependency of it exposes free space.
///
/// Downloads use background_downloader: on iOS a URLSession that goes on
/// while the app is in the background; pause and resume need a server that
/// supports range requests. Files are deleted unless their sha256 matches.
/// Models gated behind a Hugging Face login are not supported.
///
/// Files live in `models/<id>/` under the app support directory.
library;

export 'src/data/fake_model_store.dart';
export 'src/domain/fit.dart';
export 'src/domain/model_catalog.dart';
export 'src/domain/model_entry.dart';
export 'src/domain/model_state.dart';
export 'src/domain/model_store.dart';
export 'src/model_store_module.dart';
