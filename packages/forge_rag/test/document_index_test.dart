import 'package:drift/drift.dart' show Variable, driftRuntimeOptions;

import 'dart:io';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forge_llm/forge_llm.dart';
import 'package:forge_rag/forge_rag.dart';
import 'package:forge_rag/src/data/drift_document_index.dart';
import 'package:forge_rag/src/data/rag_database.dart';
import 'package:forge_rag/src/data/text_extractor.dart';

class _Pages implements TextExtractor {
  _Pages(this.pages);

  final List<String> pages;

  @override
  Future<List<String>> extract(String path, SourceKind kind) async => pages;
}

void main() {
  late RagDatabase db;
  late FakeLlmEngine engine;

  setUpAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);

  setUp(() async {
    db = RagDatabase(NativeDatabase.memory());
    engine = FakeLlmEngine(embeddingSize: 16);
    await engine.load(const ModelSpec(path: 'embed.gguf'));
  });
  tearDown(() => db.close());

  DriftDocumentIndex indexOf(
    List<String> pages, {
    int embedBatchSize = 2,
    String model = 'embed-v1',
    LlmEngine? engineOverride,
  }) => DriftDocumentIndex(
    db,
    engineOverride ?? engine,
    embeddingModel: model,
    extractor: _Pages(pages),
    embedBatchSize: embedBatchSize,
  );

  Future<RagDocument> add(
    DocumentIndex index,
    String title, {
    SourceKind kind = SourceKind.text,
  }) async {
    final events = await index
        .addDocument('/x/$title.txt', kind, title: title)
        .toList();
    expect(events.last, isA<IndexDone>(), reason: '$events');
    return (events.last as IndexDone).document;
  }

  Future<int> ftsMatches(String word) async =>
      (await db
              .customSelect(
                'SELECT rowid FROM rag_chunks_fts WHERE rag_chunks_fts MATCH ?',
                variables: [Variable.withString(word)],
              )
              .get())
          .length;

  test(
    'adds a document, reporting progress, and finds the right chunk',
    () async {
      final page1 = List.filled(120, 'Rent is due on the first of the month.');
      final index = indexOf([
        page1.join(' '),
        'The landlord must give thirty days notice before entering.',
      ]);
      final events = await index
          .addDocument('/x/lease.txt', SourceKind.text, title: 'Lease')
          .toList();

      expect(events.first, isA<IndexExtracting>());
      expect(events[1], isA<IndexChunking>());
      final embedding = events.whereType<IndexEmbedding>().toList();
      expect(embedding.first.done, 0);
      expect(embedding.last.done, embedding.last.total);
      expect(embedding.last.total, greaterThan(2));
      final doc = (events.last as IndexDone).document;
      expect(doc.title, 'Lease');
      expect(doc.pageCount, 2);
      expect(doc.status, DocumentStatus.ready);

      final hits = (await index.search(
        'landlord notice entering',
        limit: 3,
      )).valueOrNull!;
      expect(hits.first.chunk.page, 2);
      expect(hits.first.documentTitle, 'Lease');
      expect(hits.first.origin, HitOrigin.both);
      expect(hits, hasLength(3));
    },
  );

  test('the title defaults to the file name', () async {
    final events = await indexOf(['Some text.'])
        .addDocument('/docs/My Notes.md', SourceKind.markdown)
        .toList();
    expect((events.last as IndexDone).document.title, 'My Notes');
  });

  test('a document without text fails and leaves nothing', () async {
    final index = indexOf(['  ', '\n']);
    final events = await index
        .addDocument('/x/scan.pdf', SourceKind.pdf)
        .toList();
    final failed = events.last as IndexFailed;
    expect(failed.failure, isA<NoTextFailure>());
    expect(await index.documents().first, isEmpty);
  });

  test('an embedding failure drops the half-built document', () async {
    final index = indexOf(['Some text here.']);
    engine.failure = const LlmInferenceFailure('boom');
    final events = await index
        .addDocument('/x/a.txt', SourceKind.text)
        .toList();
    expect((events.last as IndexFailed).failure, isA<LlmInferenceFailure>());
    expect(await index.documents().first, isEmpty);
    expect(await db.select(db.ragChunks).get(), isEmpty);
  });

  test('delete removes the chunks and their search rows', () async {
    final index = indexOf(['Zebras graze quietly.']);
    final doc = await add(index, 'zoo');
    expect(await ftsMatches('zebras'), 1);

    expect((await index.delete(doc.id)).isOk, isTrue);
    expect(await db.select(db.ragChunks).get(), isEmpty);
    expect(await ftsMatches('zebras'), 0);
    expect(await index.documents().first, isEmpty);
    expect((await index.search('zebras')).valueOrNull, isEmpty);
    expect((await index.delete(doc.id)).isOk, isTrue);
  });

  test('the document filter narrows the search', () async {
    final a = await add(indexOf(['Apples grow on trees.']), 'a');
    final b = await add(indexOf(['Apples are sold at the market.']), 'b');
    final index = indexOf(const []);

    final all = (await index.search('apples')).valueOrNull!;
    expect(all.map((h) => h.chunk.documentId).toSet(), {a.id, b.id});

    final onlyB = (await index.search(
      'apples',
      documentIds: {b.id},
    )).valueOrNull!;
    expect(onlyB.map((h) => h.chunk.documentId), [b.id]);
  });

  test('documents are listed newest first', () async {
    final first = await add(indexOf(['One.']), 'first');
    await Future<void>.delayed(const Duration(milliseconds: 1100));
    final second = await add(indexOf(['Two.']), 'second');
    final listed = await indexOf(const []).documents().first;
    expect(listed.map((d) => d.id), [second.id, first.id]);
  });

  test(
    'an empty query finds nothing, a query with punctuation is safe',
    () async {
      final index = indexOf(['Hello "world" (again).']);
      await add(index, 'h');
      expect((await index.search('  ')).valueOrNull, isEmpty);
      expect((await index.search('"world" AND (')).isOk, isTrue);
    },
  );

  test('a search failure of the engine is a failure result', () async {
    final index = indexOf(['Text.']);
    await add(index, 't');
    engine.failure = const LlmNotLoadedFailure();
    expect((await index.search('text')).failureOrNull, isA<LlmFailure>());
  });

  test('cancelling the stream midway drops the document', () async {
    final index = indexOf([
      List.filled(200, 'Some words here.').join(' '),
    ], embedBatchSize: 1);
    await index
        .addDocument('/x/a.txt', SourceKind.text)
        .firstWhere((e) => e is IndexEmbedding && e.done > 0);
    expect(await index.documents().first, isEmpty);
    expect(await db.select(db.ragChunks).get(), isEmpty);
    expect(await ftsMatches('words'), 0);
  });

  test('a cancel after the document is complete keeps it', () async {
    final index = indexOf(['Some words here.']);
    await index
        .addDocument('/x/a.txt', SourceKind.text)
        .firstWhere((e) => e is IndexDone);
    expect(await index.documents().first, hasLength(1));
  });

  test('chunks are written batch by batch while indexing', () async {
    final index = indexOf([
      List.filled(200, 'Some words here.').join(' '),
    ], embedBatchSize: 1);
    final counts = <int>[];
    await for (final event in index.addDocument('/x/a.txt', SourceKind.text)) {
      if (event is IndexEmbedding) {
        counts.add((await db.select(db.ragChunks).get()).length);
      }
    }
    expect(counts.first, 0);
    expect(counts.last, greaterThan(1));
    expect(counts, orderedEquals([...counts]..sort()));
  });

  test('an unfinished document is removed when the database opens', () async {
    final dir = await Directory.systemTemp.createTemp('rag_open');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/rag.sqlite');
    final first = RagDatabase(NativeDatabase(file));
    await first
        .into(first.ragDocuments)
        .insert(
          RagDocumentsCompanion.insert(
            id: 'x',
            title: 'x',
            kind: SourceKind.text,
            pageCount: 1,
            addedAt: DateTime(2026),
            status: DocumentStatus.indexing,
            embeddingModel: 'm',
            dimension: 2,
          ),
        );
    await first
        .into(first.ragChunks)
        .insert(
          RagChunksCompanion.insert(
            documentId: 'x',
            page: 1,
            ordinal: 0,
            body: 'leftover',
            embedding: Uint8List(8),
          ),
        );
    await first.close();

    final second = RagDatabase(NativeDatabase(file));
    addTearDown(second.close);
    expect(await second.select(second.ragDocuments).get(), isEmpty);
    expect(await second.select(second.ragChunks).get(), isEmpty);
  });

  test(
    'another embedding model makes search fail, naming the documents',
    () async {
      final old = await add(indexOf(['Apples grow.']), 'old');
      final index = indexOf(const [], model: 'embed-v2');
      final failure = (await index.search('apples')).failureOrNull;
      expect(failure, isA<EmbeddingMismatchFailure>());
      final stale = (failure! as EmbeddingMismatchFailure).staleDocuments;
      expect(stale.map((d) => d.id), [old.id]);
      expect(stale.single.embeddingModel, 'embed-v1');
      expect(stale.single.dimension, 16);
    },
  );

  test(
    'another vector length makes search fail even with the same id',
    () async {
      await add(indexOf(['Apples grow.']), 'old');
      final other = FakeLlmEngine(embeddingSize: 4);
      await other.load(const ModelSpec(path: 'x'));
      final failure = (await indexOf(
        const [],
        engineOverride: other,
      ).search('apples')).failureOrNull;
      expect(failure, isA<EmbeddingMismatchFailure>());
    },
  );

  test('the mismatch only counts the searched documents', () async {
    final old = await add(indexOf(['Apples grow.']), 'old');
    final fresh = await add(
      indexOf(['Apples are red.'], model: 'embed-v2'),
      'fresh',
    );
    final index = indexOf(const [], model: 'embed-v2');
    expect(
      (await index.search('apples', documentIds: {fresh.id})).isOk,
      isTrue,
    );
    expect(
      (await index.search('apples', documentIds: {old.id})).failureOrNull,
      isA<EmbeddingMismatchFailure>(),
    );
  });

  test('batches of different vector lengths fail the document', () async {
    final odd = _ShrinkingEngine(embeddingSize: 16);
    await odd.load(const ModelSpec(path: 'x'));
    final index = indexOf(
      [List.filled(200, 'Some words here.').join(' ')],
      embedBatchSize: 1,
      engineOverride: odd,
    );
    final events = await index
        .addDocument('/x/a.txt', SourceKind.text)
        .toList();
    expect((events.last as IndexFailed).failure, isA<LlmInferenceFailure>());
    expect(await index.documents().first, isEmpty);
    expect(await db.select(db.ragChunks).get(), isEmpty);
  });

  group('keyword search treats FTS operators as plain words', () {
    late DriftDocumentIndex index;
    late RagDocument a;
    late RagDocument b;

    setUp(() async {
      a = await add(indexOf(['Alpha beta gamma.']), 'a');
      b = await add(indexOf(['Delta epsilon zeta.']), 'b');
      index = indexOf(const []);
    });

    HitOrigin? originOf(List<SearchHit> hits, RagDocument doc) => hits
        .where((h) => h.chunk.documentId == doc.id)
        .map((h) => h.origin)
        .firstOrNull;

    Future<List<SearchHit>> hitsFor(String query) async =>
        (await index.search(query)).valueOrNull!;

    test('NEAR', () async {
      final hits = await hitsFor('NEAR(alpha gamma, 3)');
      expect(originOf(hits, a), HitOrigin.both);
      expect(originOf(hits, b), HitOrigin.vector);
    });

    test('column filter', () async {
      final hits = await hitsFor('body:delta');
      expect(originOf(hits, b), HitOrigin.both);
      expect(originOf(hits, a), HitOrigin.vector);
    });

    test('prefix star finds no prefix matches', () async {
      final hits = await hitsFor('alp*');
      expect(hits.map((h) => h.origin), everyElement(HitOrigin.vector));
    });

    test('minus does not exclude', () async {
      final hits = await hitsFor('-alpha');
      expect(originOf(hits, a), HitOrigin.both);
    });
  });
}

/// Embeds its first batch with 16 numbers and every later one with 8.
class _ShrinkingEngine extends FakeLlmEngine {
  _ShrinkingEngine({super.embeddingSize});

  var _calls = 0;

  @override
  Future<List<List<double>>> embedBatch(List<String> texts) async {
    final vectors = await super.embedBatch(texts);
    return _calls++ == 0 ? vectors : [for (final v in vectors) v.sublist(0, 8)];
  }
}
