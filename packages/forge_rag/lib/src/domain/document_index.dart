import 'package:forge_core/forge_core.dart';

import 'rag_models.dart';

sealed class IndexProgress {
  const IndexProgress();
}

final class IndexExtracting extends IndexProgress {
  const IndexExtracting();
}

final class IndexChunking extends IndexProgress {
  const IndexChunking();
}

/// [done] of [total] chunks embedded.
final class IndexEmbedding extends IndexProgress {
  const IndexEmbedding(this.done, this.total);

  final int done;
  final int total;
}

/// The last event of a document that was indexed.
final class IndexDone extends IndexProgress {
  const IndexDone(this.document);

  final RagDocument document;
}

/// The last event of a document that was not; nothing of it is kept.
final class IndexFailed extends IndexProgress {
  const IndexFailed(this.failure);

  final Failure failure;
}

/// The documents on the device and search over their text. Searching and
/// indexing need the embedding model loaded in the `LlmEngine`.
abstract interface class DocumentIndex {
  /// Indexes the file at [path]; ends with [IndexDone] or [IndexFailed]. A
  /// scan without text fails with `NoTextFailure`. Cancelling the stream
  /// drops the document. [title] defaults to the file name.
  Stream<IndexProgress> addDocument(
    String path,
    SourceKind kind, {
    String? title,
  });

  /// Removes the document and its chunks; unknown ids are fine.
  Future<Result<void>> delete(String id);

  /// Newest first, with documents still being indexed.
  Stream<List<RagDocument>> documents();

  /// The best [limit] chunks of the ready documents ([documentIds] narrows
  /// them), by vector and keyword search fused.
  Future<Result<List<SearchHit>>> search(
    String query, {
    Set<String>? documentIds,
    int limit = 5,
  });
}
