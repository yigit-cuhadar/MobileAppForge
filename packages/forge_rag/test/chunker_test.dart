import 'package:flutter_test/flutter_test.dart';
import 'package:forge_rag/src/domain/chunker.dart';

void main() {
  // One character per token keeps the arithmetic readable.
  int chars(String text) => text.length;

  test('short pages are one chunk each and never merge', () {
    final drafts = chunkPages(['First page.', '', 'Third page.']);
    expect(drafts.map((d) => (d.page, d.ordinal, d.text)), [
      (1, 0, 'First page.'),
      (3, 1, 'Third page.'),
    ]);
  });

  test('paragraphs are packed up to the target and cut between them', () {
    final drafts = chunkPages(
      ['aaaaaaaa\n\nbbbbbbbb\n\ncccccccc'],
      targetTokens: 20,
      overlap: 0,
      countTokens: chars,
    );
    expect(drafts.map((d) => d.text), ['aaaaaaaa bbbbbbbb', 'cccccccc']);
  });

  test('an oversize paragraph is cut at sentence boundaries', () {
    final drafts = chunkPages(
      ['One two three. Four five six. Seven eight nine.'],
      targetTokens: 30,
      overlap: 0,
      countTokens: chars,
    );
    expect(drafts.map((d) => d.text), [
      'One two three. Four five six.',
      'Seven eight nine.',
    ]);
  });

  test('a sentence over the target is cut between words', () {
    final drafts = chunkPages(
      ['aaa bbb ccc ddd eee'],
      targetTokens: 8,
      overlap: 0,
      countTokens: chars,
    );
    expect(drafts.map((d) => d.text), ['aaa bbb', 'ccc ddd', 'eee']);
    expect(drafts.every((d) => d.text.length <= 8), isTrue);
  });

  test('each chunk starts with the tail of the one before', () {
    final drafts = chunkPages(
      ['Aaaa aaaa. Bbbb bbbb. Cccc cccc. Dddd dddd.'],
      targetTokens: 24,
      overlap: 0.5,
      countTokens: chars,
    );
    expect(drafts.map((d) => d.text), [
      'Aaaa aaaa. Bbbb bbbb.',
      'Bbbb bbbb. Cccc cccc.',
      'Cccc cccc. Dddd dddd.',
    ]);
  });

  test('overlap never crosses a page', () {
    final drafts = chunkPages(
      ['Aaaa aaaa. Bbbb bbbb.', 'Cccc cccc.'],
      targetTokens: 24,
      overlap: 0.5,
      countTokens: chars,
    );
    expect(drafts.last.text, 'Cccc cccc.');
    expect(drafts.last.page, 2);
  });

  test('the default counter is about four characters to a token', () {
    final text = List.filled(600, 'word').join(' ');
    final drafts = chunkPages([text]);
    expect(drafts.length, greaterThan(1));
    for (final draft in drafts) {
      expect(approximateTokens(draft.text), lessThanOrEqualTo(500));
    }
  });

  test('a word over the target is cut between characters', () {
    final drafts = chunkPages(
      ['ab ccccccccccccccc dd'],
      targetTokens: 6,
      overlap: 0,
      countTokens: chars,
    );
    expect(drafts.map((d) => d.text), ['ab', 'cccccc', 'cccccc', 'ccc dd']);
  });

  test('Chinese and Japanese sentences end at 。！？', () {
    final drafts = chunkPages(
      ['今日は天気です。明日は雨です！本当ですか？'],
      targetTokens: 9,
      overlap: 0,
      countTokens: chars,
    );
    expect(drafts.map((d) => d.text), ['今日は天気です。', '明日は雨です！', '本当ですか？']);
  });
}
