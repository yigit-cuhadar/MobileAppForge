import 'package:llamadart/llamadart.dart';

import '../domain/llm_failure.dart';
import '../domain/llm_models.dart';

final _outOfMemory = RegExp(
  r'out of memory|not enough memory|insufficient memory|failed to allocate|'
  r'unable to allocate|alloc(ation)? fail',
  caseSensitive: false,
);

/// Maps what llamadart throws to an [LlmFailure]; [loading] is true while a
/// model loads, where a runtime error means the load failed.
LlmFailure mapLlamaError(Object error, {bool loading = false}) {
  if (error is LlmFailure) return error;
  if (error is LlamaException) {
    final text = '${error.message} ${error.details ?? ''}';
    if (error is LlamaGpuMemoryFitException || _outOfMemory.hasMatch(text)) {
      return LlmOutOfMemoryFailure(error.message, cause: error);
    }
    if (error is LlamaModelUnloadedException) {
      return const LlmNotLoadedFailure();
    }
    if (error is LlamaContextException && !loading) {
      return const LlmNotLoadedFailure();
    }
    return loading
        ? LlmLoadFailure(error.message, cause: error)
        : LlmInferenceFailure(error.message, cause: error);
  }
  final message = '$error';
  return loading
      ? LlmLoadFailure(message, cause: error)
      : LlmInferenceFailure(message, cause: error);
}

/// Turns llamadart's chat chunks into events: text as [TokenEvent]s, each
/// tool call as a [ToolCallEvent] (llamadart sends a call whole, in the
/// final chunk), then one [DoneEvent].
///
/// [stopped] is true when the caller ended the chat early; [unloaded] when
/// the model went away under it, which fails the chat. Errors of [chunks]
/// are mapped to [LlmFailure]s.
Stream<LlmEvent> mapChunks(
  Stream<LlamaCompletionChunk> chunks, {
  required bool Function() stopped,
  required bool Function() unloaded,
}) async* {
  final clock = Stopwatch()..start();
  Duration? firstToken;
  String? finishReason;
  LlamaGenerationUsage? usage;
  var tokenEvents = 0;
  try {
    await for (final chunk in chunks) {
      usage = chunk.usage ?? usage;
      for (final choice in chunk.choices) {
        finishReason = choice.finishReason ?? finishReason;
        final text = choice.delta.content;
        if (text != null && text.isNotEmpty) {
          firstToken ??= clock.elapsed;
          tokenEvents++;
          yield TokenEvent(text);
        }
        for (final call
            in choice.delta.toolCalls ?? <LlamaCompletionChunkToolCall>[]) {
          yield ToolCallEvent(
            call.function?.name ?? '',
            call.function?.arguments ?? '',
            id: call.id,
          );
        }
      }
    }
  } on Object catch (error, stack) {
    Error.throwWithStackTrace(mapLlamaError(error), stack);
  }
  if (!stopped() && unloaded()) throw const LlmNotLoadedFailure();
  final duration = usage?.duration ?? clock.elapsed;
  yield DoneEvent(
    AnswerStats(
      promptTokens: usage?.promptTokens ?? 0,
      completionTokens: usage?.completionTokens ?? tokenEvents,
      timeToFirstToken: usage?.timeToFirstToken ?? firstToken ?? duration,
      duration: duration,
      stopReason: stopped()
          ? StopReason.cancelled
          : finishReason == 'length'
          ? StopReason.length
          : StopReason.end,
    ),
  );
}

LlamaChatMessage toLlamaMessage(ChatMessage message) {
  if (message.role == ChatRole.tool) {
    return LlamaChatMessage.withContent(
      role: LlamaChatRole.tool,
      content: [
        LlamaToolResultContent(
          name: message.toolName ?? '',
          result: message.text,
          id: message.callId,
        ),
      ],
    );
  }
  final role = switch (message.role) {
    ChatRole.system => LlamaChatRole.system,
    ChatRole.user => LlamaChatRole.user,
    _ => LlamaChatRole.assistant,
  };
  if (message.images.isEmpty && message.toolCalls.isEmpty) {
    return LlamaChatMessage.fromText(role: role, text: message.text);
  }
  return LlamaChatMessage.withContent(
    role: role,
    content: [
      for (final image in message.images) LlamaImageContent(bytes: image),
      if (message.text.isNotEmpty) LlamaTextContent(message.text),
      for (final call in message.toolCalls)
        LlamaToolCallContent(
          name: call.name,
          arguments: call.arguments ?? const {},
          rawJson: call.rawArguments,
          id: call.id,
        ),
    ],
  );
}
