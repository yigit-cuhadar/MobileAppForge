import 'package:flutter_test/flutter_test.dart';
import 'package:forge_llm/forge_llm.dart';
import 'package:forge_rag/forge_rag.dart';

SearchHit hit(int id, String doc, int page, String text) => SearchHit(
  chunk: Chunk(
    id: id,
    documentId: 'doc$doc',
    page: page,
    ordinal: id,
    text: text,
  ),
  documentTitle: doc,
  score: 1,
  origin: HitOrigin.both,
);

void main() {
  final hits = [
    hit(1, 'Lease', 3, 'Rent is due on the first.'),
    hit(2, 'Manual', 12, 'x' * 300),
  ];

  test('builds a system and a user message with numbered sources', () {
    final messages = buildGroundedMessages('When is rent due?', hits);
    expect(messages.map((m) => m.role), [ChatRole.system, ChatRole.user]);
    expect(messages.first.text, startsWith(defaultGroundedSystemPrompt));
    expect(messages.first.text, contains('not in the documents'));
    expect(messages.last.text, contains('[1] Lease, page 3\nRent is due'));
    expect(messages.last.text, contains('[2] Manual, page 12'));
    expect(messages.last.text, endsWith('Question: When is rent due?'));
  });

  test('uses the given system prompt', () {
    final messages = buildGroundedMessages(
      'q',
      hits,
      systemPrompt: 'Be brief.',
    );
    expect(messages.first.text, startsWith('Be brief.'));
  });

  test('parses citations in order, once each, ignoring unknown numbers', () {
    final sources = parseCitations(
      'Due monthly [2]. Also first [1][2], see [1, 2] and [7] and [0].',
      hits,
    );
    expect(sources.map((s) => (s.documentId, s.page)), [
      ('docManual', 12),
      ('docLease', 3),
    ]);
    expect(sources.first.snippet.length, 201);
    expect(sources.first.snippet, endsWith('…'));
    expect(sources.last.snippet, 'Rent is due on the first.');
  });

  test('snippets are cut between characters, not inside one', () {
    final emoji = [hit(1, 'T', 1, '👨‍👩‍👧' * 300)];
    final snippet = parseCitations('[1]', emoji).single.snippet;
    expect(snippet, '${'👨‍👩‍👧' * 200}…');
  });

  test('an answer without citations has no sources', () {
    expect(parseCitations('It is not in the documents.', hits), isEmpty);
  });
}
