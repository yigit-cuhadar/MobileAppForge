import 'package:characters/characters.dart';
import 'package:forge_llm/forge_llm.dart';

import 'rag_models.dart';

const defaultGroundedSystemPrompt =
    'You answer questions using only the numbered sources the user provides.';

/// The messages that make the model answer from [hits]: the sources numbered
/// [1], [2], ... in order, an instruction to cite them that way, and to say
/// the answer is not in the documents when no source fits.
List<ChatMessage> buildGroundedMessages(
  String question,
  List<SearchHit> hits, {
  String systemPrompt = defaultGroundedSystemPrompt,
}) {
  final sources = StringBuffer();
  for (var i = 0; i < hits.length; i++) {
    final hit = hits[i];
    sources
      ..writeln('[${i + 1}] ${hit.documentTitle}, page ${hit.chunk.page}')
      ..writeln(hit.chunk.text)
      ..writeln();
  }
  return [
    ChatMessage.system(
      '$systemPrompt Cite every statement with the number of its source in '
      'square brackets, like [1] or [1][2]. If no source answers the '
      'question, say that the answer is not in the documents; do not guess.',
    ),
    ChatMessage.user(
      'Sources:\n\n$sources'
      'Question: $question',
    ),
  ];
}

final _citation = RegExp(r'\[(\d+(?:\s*[,;]\s*\d+)*)\]');

/// The sources [answer] cites, in order of first citation, once each.
/// Numbers outside [hits] are ignored.
List<Source> parseCitations(String answer, List<SearchHit> hits) {
  final seen = <int>{};
  final sources = <Source>[];
  for (final match in _citation.allMatches(answer)) {
    for (final part in match.group(1)!.split(RegExp(r'[,;]'))) {
      final number = int.tryParse(part.trim());
      if (number == null ||
          number < 1 ||
          number > hits.length ||
          !seen.add(number)) {
        continue;
      }
      final hit = hits[number - 1];
      sources.add(
        Source(
          documentId: hit.chunk.documentId,
          title: hit.documentTitle,
          page: hit.chunk.page,
          snippet: _snippet(hit.chunk.text),
        ),
      );
    }
  }
  return sources;
}

const _snippetLength = 200;

String _snippet(String text) {
  final characters = text.characters;
  return characters.length <= _snippetLength
      ? text
      : '${characters.take(_snippetLength).toString().trimRight()}…';
}
