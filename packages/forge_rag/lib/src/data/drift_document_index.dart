import 'package:drift/drift.dart';
import 'package:forge_core/forge_core.dart';
import 'package:forge_llm/forge_llm.dart';
import 'package:path/path.dart' as p;

import '../domain/chunker.dart';
import '../domain/document_index.dart';
import '../domain/rag_failure.dart';
import '../domain/rag_models.dart';
import '../domain/search_math.dart';
import 'rag_database.dart';
import 'text_extractor.dart';

/// [DocumentIndex] on [RagDatabase]; embeddings come from [engine], whose
/// loaded model must be an embedding model.
class DriftDocumentIndex implements DocumentIndex {
  DriftDocumentIndex(
    this._db,
    this._engine, {
    this._extractor = const FileTextExtractor(),
    this.countTokens = approximateTokens,
    this.embedBatchSize = 8,
  });

  final RagDatabase _db;
  final LlmEngine _engine;
  final TextExtractor _extractor;
  final TokenCounter countTokens;
  final int embedBatchSize;

  @override
  Stream<IndexProgress> addDocument(
    String path,
    SourceKind kind, {
    String? title,
  }) async* {
    String? documentId;
    var finished = false;
    try {
      yield const IndexExtracting();
      final pages = await _extractor.extract(path, kind);
      if (pages.every((page) => page.trim().isEmpty)) {
        throw const NoTextFailure();
      }

      yield const IndexChunking();
      final drafts = chunkPages(pages, countTokens: countTokens);

      final id = documentId = newRequestId();
      final addedAt = DateTime.now();
      final name = title ?? p.basenameWithoutExtension(path);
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
            ),
          );

      final embeddings = <List<double>>[];
      yield IndexEmbedding(0, drafts.length);
      for (var i = 0; i < drafts.length; i += embedBatchSize) {
        final batch = drafts.skip(i).take(embedBatchSize).toList();
        final vectors = await _engine.embedBatch([
          for (final draft in batch) draft.text,
        ]);
        if (vectors.length != batch.length || vectors.any((v) => v.isEmpty)) {
          throw const LlmInferenceFailure('The model returned no embedding');
        }
        embeddings.addAll(vectors);
        yield IndexEmbedding(embeddings.length, drafts.length);
      }

      await _db.transaction(() async {
        await _db.batch((batch) {
          batch.insertAll(_db.ragChunks, [
            for (var i = 0; i < drafts.length; i++)
              RagChunksCompanion.insert(
                documentId: id,
                page: drafts[i].page,
                ordinal: drafts[i].ordinal,
                body: drafts[i].text,
                embedding: encodeEmbedding(embeddings[i]),
              ),
          ]);
        });
        await (_db.update(
          _db.ragDocuments,
        )..where((d) => d.id.equals(id))).write(
          const RagDocumentsCompanion(status: Value(DocumentStatus.ready)),
        );
      });
      finished = true;
      yield IndexDone(
        RagDocument(
          id: id,
          title: name,
          kind: kind,
          pageCount: pages.length,
          addedAt: addedAt,
          status: DocumentStatus.ready,
        ),
      );
    } catch (error, stack) {
      finished = true;
      await _drop(documentId);
      yield IndexFailed(_failureOf(error, stack));
    } finally {
      // Cancelled by the listener.
      if (!finished) await _drop(documentId);
    }
  }

  Future<void> _drop(String? id) async {
    if (id == null) return;
    await (_db.delete(_db.ragDocuments)..where((d) => d.id.equals(id))).go();
  }

  @override
  Future<Result<void>> delete(String id) => guard(() async {
    await _drop(id);
  });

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
    final filter = documentIds == null
        ? ''
        : 'AND c.document_id IN (${List.filled(documentIds.length, '?').join(',')})';
    final filterVars = [
      for (final id in documentIds ?? const <String>{}) Variable.withString(id),
    ];

    final queryVector = await _engine.embed(query);
    final rows = await _db
        .customSelect(
          'SELECT c.id AS id, c.embedding AS embedding FROM rag_chunks c '
          'JOIN rag_documents d ON d.id = c.document_id '
          "WHERE d.status = 'ready' $filter",
          variables: filterVars,
        )
        .get();
    final vectorIds = await rankByCosine(queryVector, {
      for (final row in rows)
        row.read<int>('id'): row.read<Uint8List>('embedding'),
    }, limit: pool);

    final keywordIds = await _keywordIds(query, filter, filterVars, pool);
    final fused = reciprocalRankFusion(vectorIds, keywordIds, limit: limit);
    return _hits(fused);
  });

  Future<List<int>> _keywordIds(
    String query,
    String filter,
    List<Variable> filterVars,
    int pool,
  ) async {
    final words = RegExp(
      r'[\p{L}\p{N}]+',
      unicode: true,
    ).allMatches(query).map((m) => '"${m.group(0)}"').toSet();
    if (words.isEmpty) return const [];
    final rows = await _db
        .customSelect(
          'SELECT rag_chunks_fts.rowid AS id FROM rag_chunks_fts '
          'JOIN rag_chunks c ON c.id = rag_chunks_fts.rowid '
          'JOIN rag_documents d ON d.id = c.document_id '
          "WHERE rag_chunks_fts MATCH ? AND d.status = 'ready' $filter "
          'ORDER BY bm25(rag_chunks_fts) LIMIT ?',
          variables: [
            Variable.withString(words.join(' OR ')),
            ...filterVars,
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
  );

  Failure _failureOf(Object error, StackTrace stack) {
    if (error is Failure) return error;
    Log.e('forge_rag', 'Indexing failed', error, stack);
    return UnknownFailure('$error', error);
  }
}
