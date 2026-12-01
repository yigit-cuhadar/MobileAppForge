import 'package:characters/characters.dart';

/// Counts the tokens of a text; the app passes its model's tokenizer.
typedef TokenCounter = int Function(String text);

/// About four characters to a token.
int approximateTokens(String text) => (text.length / 4).ceil();

class ChunkDraft {
  const ChunkDraft({
    required this.page,
    required this.ordinal,
    required this.text,
  });

  final int page;
  final int ordinal;
  final String text;
}

/// Cuts [pages] (the text of page 1, 2, ...) into chunks of about
/// [targetTokens]. A chunk never spans pages. Cuts fall on paragraph, then
/// sentence, then word boundaries; each chunk starts with the last
/// [overlap] share of the one before it.
List<ChunkDraft> chunkPages(
  List<String> pages, {
  int targetTokens = 500,
  double overlap = 0.15,
  TokenCounter countTokens = approximateTokens,
}) {
  assert(targetTokens > 0 && overlap >= 0 && overlap < 1);
  final drafts = <ChunkDraft>[];
  for (var i = 0; i < pages.length; i++) {
    final units = _units(pages[i], targetTokens, countTokens);
    for (final text in _pack(units, targetTokens, overlap, countTokens)) {
      drafts.add(ChunkDraft(page: i + 1, ordinal: drafts.length, text: text));
    }
  }
  return drafts;
}

// A space after . ! ?, or right after the full-width 。！？ that have none.
final _sentenceEnd = RegExp(r'(?<=[.!?])\s+|(?<=[。！？])\s*');

/// Sentences, each at most [target] tokens; a paragraph that fits stays one.
List<String> _units(String page, int target, TokenCounter count) {
  final units = <String>[];
  for (final raw in page.split(RegExp(r'\n[ \t]*\n'))) {
    final paragraph = raw.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (paragraph.isEmpty) continue;
    if (count(paragraph) <= target) {
      units.add(paragraph);
      continue;
    }
    for (final sentence in paragraph.split(_sentenceEnd)) {
      units.addAll(_splitWords(sentence, target, count));
    }
  }
  return units;
}

List<String> _splitWords(String text, int target, TokenCounter count) {
  if (count(text) <= target) return [text];
  final pieces = <String>[];
  var current = '';
  void add(String word) {
    final next = current.isEmpty ? word : '$current $word';
    if (current.isNotEmpty && count(next) > target) {
      pieces.add(current);
      current = word;
    } else {
      current = next;
    }
  }

  for (final word in text.split(' ')) {
    if (count(word) <= target) {
      add(word);
      continue;
    }
    // One word over the target: cut it between characters.
    if (current.isNotEmpty) pieces.add(current);
    current = '';
    for (final character in word.characters) {
      if (current.isNotEmpty && count('$current$character') > target) {
        pieces.add(current);
        current = '';
      }
      current += character;
    }
  }
  if (current.isNotEmpty) pieces.add(current);
  return pieces;
}

List<String> _pack(
  List<String> units,
  int target,
  double overlap,
  TokenCounter count,
) {
  final chunks = <String>[];
  final budget = (target * overlap).floor();
  var current = <String>[];
  var tokens = 0;
  var fresh = 0;

  void flush() {
    chunks.add(current.join(' '));
    final carried = _tail(current, budget, count);
    current = carried;
    tokens = carried.fold(0, (sum, unit) => sum + count(unit));
    fresh = 0;
  }

  for (final unit in units) {
    final cost = count(unit);
    if (fresh > 0 && tokens + cost > target) flush();
    // Carried text plus a big unit may exceed the target; drop the carry.
    if (fresh == 0 && tokens + cost > target) {
      current = [];
      tokens = 0;
    }
    current.add(unit);
    tokens += cost;
    fresh++;
  }
  if (fresh > 0) chunks.add(current.join(' '));
  return chunks;
}

/// The last whole units that fit [budget]; failing that, the last words of
/// the final unit.
List<String> _tail(List<String> units, int budget, TokenCounter count) {
  if (budget <= 0 || units.isEmpty) return [];
  final tail = <String>[];
  var tokens = 0;
  for (final unit in units.reversed) {
    final cost = count(unit);
    if (tokens + cost > budget) break;
    tail.insert(0, unit);
    tokens += cost;
  }
  if (tail.isNotEmpty) return tail;
  final words = units.last.split(' ');
  final kept = <String>[];
  for (final word in words.reversed) {
    if (count([word, ...kept].join(' ')) > budget) break;
    kept.insert(0, word);
  }
  return kept.isEmpty ? [] : [kept.join(' ')];
}
