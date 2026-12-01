import 'package:drift/drift.dart';
import 'package:forge_core/forge_core.dart';
import 'package:forge_llm/forge_llm.dart';
import 'package:path/path.dart' as p;

import '../domain/chunker.dart';
import '../domain/document_index.dart';
import '../domain/rag_failure.dart';
import '../domain/rag_models.dart';
import '../domain/search_math.dart';
import 'vector_scan.dart';
import 'rag_database.dart';
import 'text_extractor.dart';

/// [DocumentIndex] on [RagDatabase]. Vectors come from [engine], whose
/// loaded model must be the embedding model [embeddingModel] names; a
/// document is only searched with the model it was indexed with.
class DriftDocumentIndex implements DocumentIndex {
  DriftDocumentIndex(
    this._db,
    this._engine, {
    required this.embeddingModel,
    this._extractor = const FileTextExtractor(),
    this.targetTokens = 500,
    this.embedBatchSize = 8,
  });

  final RagDatabase _db;
  final LlmEngine _engine;
  final TextExtractor _extractor;
  final String embeddingModel;
  final int targetTokens;
  final int embedBatchSize;

  @override
  Stream<IndexProgress> addDocument(
    String path,
    SourceKind kind, {
    String? title,
  }) async* {
    String? documentId;
    var committed = false;
    try {
      yield const IndexExtracting();
      final pages = await _extractor.extract(path, kind);
      if (pages.every((page) => page.trim().isEmpty)) {
        throw const NoTextFailure();
      }

      yield const IndexChunking();
      final drafts = chunkPages(pages, targetTokens: targetTokens);

      final id = newRequestId();
      final addedAt = DateTime.now();
      final name = title ?? p.basenameWithoutExtension(path);
      var dimension = 0;
      yield IndexEmbedding(0, drafts.length);
      for (var i = 0; i < drafts.length; i += embedBatchSize) {
        final batch = drafts.skip(i).take(embedBatchSize).toList();
        final vectors = await _engine.embedBatch([
          for (final draft in batch) draft.text,
        ]);
        if (vectors.length != batch.length ||
            vectors.any((v) => v.isEmpty || v.length != vectors.first.length)) {
          throw const LlmInferenceFailure('The model returned bad embeddings');
        }
        if (documentId == null) {
          dimension = vectors.first.length;
          documentId = id;
          await _db
              .into(_db.ragDocuments)
              .insert(
                RagDocumentsCompanion.insert(
                  id: id,
                  title: name,
                  kind: kind,
                  pageCount: pages.length,
                  addedAt: addedAt,
                  status: DocumentStatus.indexing,
                  embeddingModel: embeddingModel,
                  dimension: dimension,
                ),
              );
        } else if (vectors.first.length != dimension) {
          throw LlmInferenceFailure(
            'The embedding size changed from $dimension to '
            '${vectors.first.length}',
          );
        }
        await _db.batch((writes) {
          writes.insertAll(_db.ragChunks, [
            for (var j = 0; j < batch.length; j++)
              RagChunksCompanion.insert(
                documentId: id,
                page: batch[j].page,
                ordinal: batch[j].ordinal,
                body: batch[j].text,
                embedding: encodeEmbedding(vectors[j]),
              ),
          ]);
        });
        yield IndexEmbedding(i + batch.length, drafts.length);
      }

      await (_db.update(_db.ragDocuments)..where((d) => d.id.equals(id))).write(
        const RagDocumentsCompanion(status: Value(DocumentStatus.ready)),
      );
      // From here on the document is kept, even if the listener cancels
      // before the last event.
      committed = true;
      yield IndexDone(
        RagDocument(
          id: id,
          title: name,
          kind: kind,
          pageCount: pages.length,
          addedAt: addedAt,
          status: DocumentStatus.ready,
          embeddingModel: embeddingModel,
          dimension: dimension,
        ),
      );
    } catch (error, stack) {
      committed = true;
      await _dropQuietly(documentId);
      yield IndexFailed(_failureOf(error, stack));
    } finally {
      // The listener cancelled before the document was complete.
      if (!committed) await _dropQuietly(documentId);
    }
  }

  Future<void> _drop(String id) =>
      (_db.delete(_db.ragDocuments)..where((d) => d.id.equals(id))).go();

  Future<void> _dropQuietly(String? id) async {
    if (id == null) return;
    try {
      await _drop(id);
    } catch (error, stack) {
      Log.e('forge_rag', 'Could not drop an unfinished document', error, stack);
    }
  }

  @override
  Future<Result<void>> delete(String id) => guard(() => _drop(id));

  @override
  Stream<List<RagDocument>> documents() =>
      (_db.select(_db.ragDocuments)
            ..orderBy([(d) => OrderingTerm.desc(d.addedAt)]))
          .watch()
          .map((rows) => [for (final row in rows) _document(row)]);

  @override
  Future<Result<List<SearchHit>>> search(
    String query, {
    Set<String>? documentIds,
    int limit = 5,
  }) => guard(() async {
    if (query.trim().isEmpty || limit <= 0) return const [];
    final pool = limit * 4 < 20 ? 20 : limit * 4;
    final queryVector = await _engine.embed(query);
    await _requireSameEmbeddings(queryVector.length, documentIds);

    final vectorIds = await closestChunks(
      _db,
      queryVector,
      documentIds: documentIds,
      limit: pool,
    );
    final keywordIds = await _keywordIds(query, documentIds, pool);
    final fused = reciprocalRankFusion(vectorIds, keywordIds, limit: limit);
    return _hits(fused);
  });

  Future<void> _requireSameEmbeddings(int size, Set<String>? ids) async {
    final stale = _db.select(_db.ragDocuments)
      ..where(
        (d) =>
            d.status.equals(DocumentStatus.ready.name) &
            (d.embeddingModel.equals(embeddingModel).not() |
                d.dimension.equals(size).not()),
      );
    if (ids != null) stale.where((d) => d.id.isIn(ids));
    final rows = await stale.get();
    if (rows.isNotEmpty) {
      throw EmbeddingMismatchFailure([for (final row in rows) _document(row)]);
    }
  }

  Future<List<int>> _keywordIds(
    String query,
    Set<String>? documentIds,
    int pool,
  ) async {
    final words = RegExp(
      r'[\p{L}\p{N}]+',
      unicode: true,
    ).allMatches(query).map((m) => '"${m.group(0)}"').toSet();
    if (words.isEmpty) return const [];
    final filter = documentIds == null
        ? ''
        : 'AND c.document_id IN '
              '(${List.filled(documentIds.length, '?').join(',')})';
    final rows = await _db
        .customSelect(
          'SELECT rag_chunks_fts.rowid AS id FROM rag_chunks_fts '
          'JOIN rag_chunks c ON c.id = rag_chunks_fts.rowid '
          'JOIN rag_documents d ON d.id = c.document_id '
          "WHERE rag_chunks_fts MATCH ? AND d.status = 'ready' $filter "
          'ORDER BY bm25(rag_chunks_fts) LIMIT ?',
          variables: [
            Variable.withString(words.join(' OR ')),
            for (final id in documentIds ?? const <String>{})
              Variable.withString(id),
            Variable.withInt(pool),
          ],
        )
        .get();
    return [for (final row in rows) row.read<int>('id')];
  }

  Future<List<SearchHit>> _hits(List<FusedHit> fused) async {
    if (fused.isEmpty) return const [];
    final ids = [for (final hit in fused) hit.id];
    final query = _db.select(_db.ragChunks).join([
      innerJoin(
        _db.ragDocuments,
        _db.ragDocuments.id.equalsExp(_db.ragChunks.documentId),
      ),
    ])..where(_db.ragChunks.id.isIn(ids));
    final byId = {
      for (final row in await query.get())
        row.readTable(_db.ragChunks).id: (
          row.readTable(_db.ragChunks),
          row.readTable(_db.ragDocuments).title,
        ),
    };
    return [
      for (final hit in fused)
        if (byId[hit.id] case (final chunk, final title))
          SearchHit(
            chunk: Chunk(
              id: chunk.id,
              documentId: chunk.documentId,
              page: chunk.page,
              ordinal: chunk.ordinal,
              text: chunk.body,
            ),
            documentTitle: title,
            score: hit.score,
            origin: hit.origin,
          ),
    ];
  }

  RagDocument _document(DocumentRow row) => RagDocument(
    id: row.id,
    title: row.title,
    kind: row.kind,
    pageCount: row.pageCount,
    addedAt: row.addedAt,
    status: row.status,
    embeddingModel: row.embeddingModel,
    dimension: row.dimension,
  );

  Failure _failureOf(Object error, StackTrace stack) {
    if (error is Failure) return error;
    Log.e('forge_rag', 'Indexing failed', error, stack);
    return UnknownFailure('$error', error);
  }
}
