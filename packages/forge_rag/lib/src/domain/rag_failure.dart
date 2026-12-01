import 'package:forge_core/forge_core.dart';

import 'rag_models.dart';

/// The document has no text to index: a scan, or empty.
final class NoTextFailure extends Failure {
  const NoTextFailure([super.message = 'The document contains no text']);
}

/// The file could not be read or parsed.
final class ExtractionFailure extends Failure {
  const ExtractionFailure(super.message, {super.cause});
}

/// A search found documents indexed with another embedding model, or another
/// vector length, than the one now loaded. Their vectors cannot be compared
/// with the query's: [staleDocuments] must be indexed again.
final class EmbeddingMismatchFailure extends Failure {
  const EmbeddingMismatchFailure(this.staleDocuments)
    : super('Documents were indexed with another embedding model');

  final List<RagDocument> staleDocuments;
}
