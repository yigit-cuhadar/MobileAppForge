import 'package:forge_core/forge_core.dart';
import 'package:forge_llm/forge_llm.dart';
import 'package:get_it/get_it.dart';

import 'data/drift_document_index.dart';
import 'data/rag_database.dart';
import 'domain/document_index.dart';

/// Registers [DocumentIndex] over `rag.sqlite` at [databasePath], which the
/// app chooses. Needs [LlmEngine] registered (`LlmModule`); the app loads
/// the embedding model before indexing or searching.
class RagModule implements FeatureModule {
  const RagModule({required this.databasePath});

  final String databasePath;

  @override
  void register(GetIt sl) {
    sl
      ..registerLazySingleton<RagDatabase>(
        () => RagDatabase.file(databasePath),
        dispose: (db) => db.close(),
      )
      ..registerLazySingleton<DocumentIndex>(
        () => DriftDocumentIndex(sl<RagDatabase>(), sl<LlmEngine>()),
      );
  }
}
