import 'dart:convert';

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
    if (error is LlamaStateException) return const LlmCancelledFailure();
    if (loading) return LlmLoadFailure(error.message, cause: error);
    return LlmInferenceFailure(error.message, cause: error);
  }
  final message = '$error';
  return loading
      ? LlmLoadFailure(message, cause: error)
      : LlmInferenceFailure(message, cause: error);
}

/// llamadart reports `length` when the token limit or the context ended the
/// answer; any other finish is the model's own end.
StopReason stopReasonOf(String? finishReason, {required bool stopped}) {
  if (stopped) return StopReason.cancelled;
  return finishReason == 'length' ? StopReason.length : StopReason.end;
}

/// A tool call's arguments arrive as JSON text; text that is not a JSON
/// object gives no arguments.
Map<String, Object?> parseToolArguments(String json) {
  if (json.trim().isEmpty) return const {};
  try {
    final decoded = jsonDecode(json);
    return decoded is Map ? decoded.cast<String, Object?>() : const {};
  } on FormatException {
    return const {};
  }
}

LlamaChatMessage toLlamaMessage(ChatMessage message) {
  final role = switch (message.role) {
    ChatRole.system => LlamaChatRole.system,
    ChatRole.user => LlamaChatRole.user,
    ChatRole.assistant => LlamaChatRole.assistant,
    ChatRole.tool => LlamaChatRole.tool,
  };
  if (message.images.isEmpty) {
    return LlamaChatMessage.fromText(role: role, text: message.text);
  }
  return LlamaChatMessage.withContent(
    role: role,
    content: [
      for (final image in message.images) LlamaImageContent(bytes: image),
      LlamaTextContent(message.text),
    ],
  );
}
