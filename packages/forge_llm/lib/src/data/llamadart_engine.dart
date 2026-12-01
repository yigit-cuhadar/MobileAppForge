import 'package:llamadart/llamadart.dart';

import '../domain/llm_engine.dart';
import '../domain/llm_failure.dart';
import '../domain/llm_models.dart';
import 'llamadart_mapping.dart';

/// [LlmEngine] on llamadart (llama.cpp): Metal on an iOS device, CPU on the
/// simulator. Nothing outside this file and `llamadart_mapping.dart` imports
/// llamadart, so the runtime can be replaced.
class LlamadartEngine implements LlmEngine {
  final LlamaEngine _engine = LlamaEngine(LlamaBackend());
  bool _stopped = false;

  @override
  bool get isLoaded => _engine.isReady;

  @override
  Future<void> load(ModelSpec spec) async {
    await unload();
    final projector = spec.projectorPath;
    try {
      await _engine.setModel(
        LlamaModel(
          ModelSource.path(spec.path),
          projector: projector == null ? null : ModelSource.path(projector),
        ),
        params: ModelParams(
          contextSize: spec.contextLength,
          gpuLayers: spec.gpuLayers ?? ModelParams.maxGpuLayers,
        ),
      );
    } on Object catch (error) {
      throw mapLlamaError(error, loading: true);
    }
  }

  @override
  Future<void> unload() => _guard(_engine.unloadModel);

  @override
  Stream<LlmEvent> chat(ChatRequest request) async* {
    _requireLoaded();
    _stopped = false;
    final clock = Stopwatch()..start();
    Duration? firstToken;
    String? finishReason;
    LlamaGenerationUsage? usage;
    final calls = <int, ({StringBuffer name, StringBuffer arguments})>{};
    try {
      final chunks = _engine.create(
        [for (final message in request.messages) toLlamaMessage(message)],
        params: GenerationParams(
          temp: request.sampling.temperature,
          topP: request.sampling.topP,
          topK: request.sampling.topK,
          maxTokens: request.sampling.maxTokens,
          seed: request.sampling.seed,
        ),
        tools: request.tools.isEmpty
            ? null
            : [
                for (final tool in request.tools)
                  ToolDefinition.fromJsonSchema(
                    name: tool.name,
                    description: tool.description,
                    schema: tool.parameters.cast<String, dynamic>(),
                  ),
              ],
        responseFormat: request.jsonSchema == null
            ? null
            : {
                'type': 'json_schema',
                'json_schema': {'schema': request.jsonSchema},
              },
        // A model's reasoning is not part of the answer and costs tokens.
        enableThinking: false,
      );
      await for (final chunk in chunks) {
        usage = chunk.usage ?? usage;
        for (final choice in chunk.choices) {
          finishReason = choice.finishReason ?? finishReason;
          final text = choice.delta.content;
          if (text != null && text.isNotEmpty) {
            firstToken ??= clock.elapsed;
            yield TokenEvent(text);
          }
          for (final call
              in choice.delta.toolCalls ?? <LlamaCompletionChunkToolCall>[]) {
            final entry = calls.putIfAbsent(
              call.index,
              () => (name: StringBuffer(), arguments: StringBuffer()),
            );
            entry.name.write(call.function?.name ?? '');
            entry.arguments.write(call.function?.arguments ?? '');
          }
        }
      }
    } on Object catch (error) {
      throw mapLlamaError(error);
    }
    for (final call in calls.values) {
      yield ToolCallEvent(
        call.name.toString(),
        parseToolArguments(call.arguments.toString()),
      );
    }
    final duration = usage?.duration ?? clock.elapsed;
    yield DoneEvent(
      AnswerStats(
        promptTokens: usage?.promptTokens ?? 0,
        completionTokens: usage?.completionTokens ?? 0,
        timeToFirstToken: usage?.timeToFirstToken ?? firstToken ?? duration,
        duration: duration,
        stopReason: stopReasonOf(finishReason, stopped: _stopped),
      ),
    );
  }

  @override
  Future<void> stop() async {
    _stopped = true;
    _engine.cancelGeneration();
  }

  @override
  Future<List<double>> embed(String text) {
    _requireLoaded();
    return _guard(() => _engine.embed(text));
  }

  @override
  Future<List<List<double>>> embedBatch(List<String> texts) {
    _requireLoaded();
    return _guard(() => _engine.embedBatch(texts));
  }

  @override
  Future<int> countTokens(String text) {
    _requireLoaded();
    return _guard(() => _engine.getTokenCount(text));
  }

  void _requireLoaded() {
    if (!isLoaded) throw const LlmNotLoadedFailure();
  }

  Future<T> _guard<T>(Future<T> Function() body) async {
    try {
      return await body();
    } on Object catch (error) {
      throw mapLlamaError(error);
    }
  }
}
