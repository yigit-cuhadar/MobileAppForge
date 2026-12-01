import 'package:forge_core/forge_core.dart';
import 'package:forge_llm/forge_llm.dart';
import 'package:get_it/get_it.dart';

import 'data/drift_document_index.dart';
import 'data/rag_database.dart';
import 'domain/document_index.dart';

/// Registers [DocumentIndex] over `rag.sqlite` at [databasePath], which the
/// app chooses. Needs [LlmEngine] registered (`LlmModule`); the app loads
/// the embedding model before indexing or searching. [embeddingModelId]
/// names that model (its file or version): documents are stored with it and
/// searches over documents made with another one fail with
/// `EmbeddingMismatchFailure`. Chunks aim at [targetTokens].
class RagModule implements FeatureModule {
  const RagModule({
    required this.databasePath,
    required this.embeddingModelId,
    this.targetTokens = 500,
  });

  final String databasePath;
  final String embeddingModelId;
  final int targetTokens;

  @override
  void register(GetIt sl) {
    sl
      ..registerLazySingleton<RagDatabase>(
        () => RagDatabase.file(databasePath),
        dispose: (db) => db.close(),
      )
      ..registerLazySingleton<DocumentIndex>(
        () => DriftDocumentIndex(
          sl<RagDatabase>(),
          sl<LlmEngine>(),
          embeddingModel: embeddingModelId,
          targetTokens: targetTokens,
        ),
      );
  }
}
