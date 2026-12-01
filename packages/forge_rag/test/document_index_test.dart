import 'package:drift/drift.dart' show Variable;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forge_llm/forge_llm.dart';
import 'package:forge_rag/forge_rag.dart';

class _Pages implements TextExtractor {
  _Pages(this.pages);

  final List<String> pages;

  @override
  Future<List<String>> extract(String path, SourceKind kind) async => pages;
}

void main() {
  late RagDatabase db;
  late FakeLlmEngine engine;

  setUp(() async {
    db = RagDatabase(NativeDatabase.memory());
    engine = FakeLlmEngine(embeddingSize: 16);
    await engine.load(const ModelSpec(path: 'embed.gguf'));
  });
  tearDown(() => db.close());

  DriftDocumentIndex indexOf(List<String> pages, {int embedBatchSize = 2}) =>
      DriftDocumentIndex(
        db,
        engine,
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
}
