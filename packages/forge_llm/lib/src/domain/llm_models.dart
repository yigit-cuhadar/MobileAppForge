import 'dart:convert';
import 'dart:typed_data';

enum ChatRole { system, user, assistant, tool }

class ChatMessage {
  const ChatMessage({
    required this.role,
    required this.text,
    this.images = const [],
    this.toolCalls = const [],
    this.toolName,
    this.callId,
  });

  const ChatMessage.system(String text)
    : this(role: ChatRole.system, text: text);

  const ChatMessage.user(String text, {List<Uint8List> images = const []})
    : this(role: ChatRole.user, text: text, images: images);

  /// [toolCalls] are the calls this turn made, replayed in the history.
  const ChatMessage.assistant(
    String text, {
    List<ToolCallEvent> toolCalls = const [],
  }) : this(role: ChatRole.assistant, text: text, toolCalls: toolCalls);

  /// The result of the call [name] (with [callId], when it had one).
  const ChatMessage.tool(String text, {required String name, String? callId})
    : this(role: ChatRole.tool, text: text, toolName: name, callId: callId);

  final ChatRole role;
  final String text;

  /// Encoded images (JPEG, PNG); the loaded model needs a projector.
  final List<Uint8List> images;

  final List<ToolCallEvent> toolCalls;

  /// Of a tool result: the function that was called.
  final String? toolName;
  final String? callId;
}

class SamplingParams {
  const SamplingParams({
    this.temperature = 0.7,
    this.topP = 0.9,
    this.topK = 40,
    this.maxTokens = 1024,
    this.seed,
  });

  final double temperature;
  final double topP;
  final int topK;
  final int maxTokens;

  /// A fixed seed makes sampling repeatable.
  final int? seed;
}

/// A function the model may call. [parameters] is a JSON schema object.
class ToolSpec {
  const ToolSpec({
    required this.name,
    required this.description,
    required this.parameters,
  });

  final String name;
  final String description;
  final Map<String, Object?> parameters;
}

class ChatRequest {
  const ChatRequest({
    required this.messages,
    this.sampling = const SamplingParams(),
    this.jsonSchema,
    this.tools = const [],
  });

  final List<ChatMessage> messages;
  final SamplingParams sampling;

  /// Constrains the output to this JSON schema.
  final Map<String, Object?>? jsonSchema;
  final List<ToolSpec> tools;
}

enum StopReason {
  /// The model ended its answer.
  end,

  /// `SamplingParams.maxTokens` or the context was reached.
  length,

  /// `LlmEngine.stop` was called.
  cancelled,
}

class AnswerStats {
  const AnswerStats({
    required this.promptTokens,
    required this.completionTokens,
    required this.timeToFirstToken,
    required this.duration,
    required this.stopReason,
  });

  final int promptTokens;
  final int completionTokens;
  final Duration timeToFirstToken;
  final Duration duration;
  final StopReason stopReason;

  /// Completion tokens over the whole [duration]; 0 when it is zero.
  double get tokensPerSecond => duration == Duration.zero
      ? 0
      : completionTokens *
            Duration.microsecondsPerSecond /
            duration.inMicroseconds;
}

sealed class LlmEvent {
  const LlmEvent();
}

final class TokenEvent extends LlmEvent {
  const TokenEvent(this.text);

  final String text;
}

final class ToolCallEvent extends LlmEvent {
  const ToolCallEvent(this.name, this.rawArguments, {this.id});

  factory ToolCallEvent.json(
    String name,
    Map<String, Object?> arguments, {
    String? id,
  }) => ToolCallEvent(name, jsonEncode(arguments), id: id);

  final String? id;
  final String name;

  /// The arguments as the model wrote them.
  final String rawArguments;

  /// [rawArguments] decoded; null when they are not a JSON object, so the
  /// caller decides what a malformed call means.
  Map<String, Object?>? get arguments {
    if (rawArguments.trim().isEmpty) return const {};
    try {
      final decoded = jsonDecode(rawArguments);
      return decoded is Map ? decoded.cast<String, Object?>() : null;
    } on FormatException {
      return null;
    }
  }
}

/// The last event of every chat.
final class DoneEvent extends LlmEvent {
  const DoneEvent(this.stats);

  final AnswerStats stats;
}
