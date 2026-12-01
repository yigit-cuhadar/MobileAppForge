import 'package:flutter_test/flutter_test.dart';
import 'package:forge_llm/forge_llm.dart';
import 'package:forge_llm/src/data/llamadart_mapping.dart';
import 'package:llamadart/llamadart.dart';

LlamaCompletionChunk chunk({
  String? text,
  List<LlamaCompletionChunkToolCall>? calls,
  String? finish,
  LlamaGenerationUsage? usage,
}) => LlamaCompletionChunk(
  id: 'c',
  object: 'chat.completion.chunk',
  created: 0,
  model: 'm',
  choices: [
    LlamaCompletionChunkChoice(
      index: 0,
      delta: LlamaCompletionChunkDelta(content: text, toolCalls: calls),
      finishReason: finish,
    ),
  ],
  usage: usage,
);

Future<List<LlmEvent>> run(
  Stream<LlamaCompletionChunk> chunks, {
  bool stopped = false,
  bool unloaded = false,
}) => mapChunks(
  chunks,
  stopped: () => stopped,
  unloaded: () => unloaded,
).toList();

void main() {
  test('text, then a tool call and the usage in the final chunk', () async {
    final events = await run(
      Stream.fromIterable([
        chunk(text: 'Hel'),
        chunk(text: 'lo'),
        chunk(
          calls: [
            LlamaCompletionChunkToolCall(
              index: 0,
              id: 'call_1',
              function: LlamaCompletionChunkFunction(
                name: 'now',
                arguments: '{"zone":"utc"}',
              ),
            ),
          ],
          finish: 'tool_calls',
          usage: const LlamaGenerationUsage(
            promptTokens: 12,
            completionTokens: 7,
            timeToFirstToken: Duration(milliseconds: 100),
            duration: Duration(seconds: 1),
          ),
        ),
      ]),
    );
    expect(events.whereType<TokenEvent>().map((e) => e.text), ['Hel', 'lo']);
    final call = events.whereType<ToolCallEvent>().single;
    expect(call.id, 'call_1');
    expect(call.name, 'now');
    expect(call.arguments, {'zone': 'utc'});
    final stats = (events.last as DoneEvent).stats;
    expect(stats.promptTokens, 12);
    expect(stats.completionTokens, 7);
    expect(stats.timeToFirstToken, const Duration(milliseconds: 100));
    expect(stats.tokensPerSecond, 7);
    expect(stats.stopReason, StopReason.end);
  });

  test('length finish, and without usage the tokens are counted', () async {
    final events = await run(
      Stream.fromIterable([
        chunk(text: 'a'),
        chunk(text: 'b', finish: 'length'),
      ]),
    );
    final stats = (events.last as DoneEvent).stats;
    expect(stats.stopReason, StopReason.length);
    expect(stats.completionTokens, 2);
    expect(stats.promptTokens, 0);
  });

  test('stopped ends cancelled, even when the model was unloaded', () async {
    final events = await run(
      Stream.fromIterable([chunk(text: 'a', finish: 'stop')]),
      stopped: true,
      unloaded: true,
    );
    expect((events.last as DoneEvent).stats.stopReason, StopReason.cancelled);
  });

  test('an unloaded model fails the chat', () {
    expect(
      run(Stream.fromIterable([chunk(text: 'a')]), unloaded: true),
      throwsA(isA<LlmNotLoadedFailure>()),
    );
  });

  test('a mid-stream error becomes an LlmFailure after the tokens', () async {
    final events = <LlmEvent>[];
    final stream = mapChunks(
      () async* {
        yield chunk(text: 'a');
        throw LlamaInferenceException('decode failed');
      }(),
      stopped: () => false,
      unloaded: () => false,
    );
    await expectLater(
      stream.forEach(events.add),
      throwsA(isA<LlmInferenceFailure>()),
    );
    expect(events, hasLength(1));
  });

  test('malformed tool arguments are kept raw, with no decoded map', () {
    expect(const ToolCallEvent('f', '{"a":').arguments, isNull);
    expect(const ToolCallEvent('f', '[1]').arguments, isNull);
    expect(const ToolCallEvent('f', '').arguments, isEmpty);
    expect(const ToolCallEvent('f', '{"a":').rawArguments, '{"a":');
  });

  test('tokens per second is completion tokens over duration', () {
    const zero = AnswerStats(
      promptTokens: 0,
      completionTokens: 0,
      timeToFirstToken: Duration.zero,
      duration: Duration.zero,
      stopReason: StopReason.end,
    );
    expect(zero.tokensPerSecond, 0);
  });

  test('errors map to failures', () {
    expect(
      mapLlamaError(LlamaModelException('bad gguf'), loading: true),
      isA<LlmLoadFailure>(),
    );
    expect(
      mapLlamaError(LlamaStateException('x'), loading: true),
      isA<LlmLoadFailure>(),
    );
    expect(mapLlamaError(LlamaStateException('x')), isA<LlmInferenceFailure>());
    expect(
      mapLlamaError(LlamaContextException('no context')),
      isA<LlmNotLoadedFailure>(),
    );
    expect(
      mapLlamaError(LlamaModelException('Failed to allocate buffer')),
      isA<LlmOutOfMemoryFailure>(),
    );
    expect(mapLlamaError(StateError('x')), isA<LlmInferenceFailure>());
    const failure = LlmNotLoadedFailure();
    expect(mapLlamaError(failure), same(failure));
  });

  test('messages map with tool calls and results', () {
    final call = ToolCallEvent.json('now', {'a': 1}, id: 'c1');
    final assistant = toLlamaMessage(
      ChatMessage.assistant('', toolCalls: [call]),
    );
    final part = assistant.parts.single as LlamaToolCallContent;
    expect((part.id, part.name), ('c1', 'now'));
    expect(part.arguments, equals({'a': 1}));
    final result = toLlamaMessage(
      const ChatMessage.tool('noon', name: 'now', callId: 'c1'),
    );
    expect(result.role, LlamaChatRole.tool);
    final res = result.parts.single as LlamaToolResultContent;
    expect((res.id, res.name, res.result), ('c1', 'now', 'noon'));
  });
}
