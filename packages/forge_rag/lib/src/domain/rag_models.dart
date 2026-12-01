import 'package:forge_core/forge_core.dart';

enum SourceKind { pdf, text, markdown }

enum DocumentStatus {
  /// Being read, chunked and embedded; its chunks are not searchable yet.
  indexing,
  ready,
}

class RagDocument extends Equatable {
  const RagDocument({
    required this.id,
    required this.title,
    required this.kind,
    required this.pageCount,
    required this.addedAt,
    required this.status,
    required this.embeddingModel,
    required this.dimension,
  });

  final String id;
  final String title;
  final SourceKind kind;

  /// Plain text and Markdown are one page.
  final int pageCount;
  final DateTime addedAt;
  final DocumentStatus status;

  /// The embedding model that made its vectors, and their length.
  final String embeddingModel;
  final int dimension;

  @override
  List<Object?> get props => [
    id,
    title,
    kind,
    pageCount,
    addedAt,
    status,
    embeddingModel,
    dimension,
  ];
}

class Chunk extends Equatable {
  const Chunk({
    required this.id,
    required this.documentId,
    required this.page,
    required this.ordinal,
    required this.text,
  });

  final int id;
  final String documentId;

  /// 1-based.
  final int page;

  /// Position in the document, from 0.
  final int ordinal;
  final String text;

  @override
  List<Object?> get props => [id, documentId, page, ordinal, text];
}

/// Which search found a hit.
enum HitOrigin { vector, keyword, both }

class SearchHit extends Equatable {
  const SearchHit({
    required this.chunk,
    required this.documentTitle,
    required this.score,
    required this.origin,
  });

  final Chunk chunk;
  final String documentTitle;

  /// The reciprocal-rank-fusion score; only its order means anything.
  final double score;
  final HitOrigin origin;

  @override
  List<Object?> get props => [chunk, documentTitle, score, origin];
}

/// Where part of an answer came from.
class Source extends Equatable {
  const Source({
    required this.documentId,
    required this.title,
    required this.page,
    required this.snippet,
  });

  final String documentId;
  final String title;
  final int page;
  final String snippet;

  @override
  List<Object?> get props => [documentId, title, page, snippet];
}
