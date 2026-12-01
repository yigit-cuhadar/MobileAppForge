import 'package:llamadart/llamadart.dart';

import '../domain/llm_engine.dart';
import '../domain/llm_failure.dart';
import '../domain/llm_models.dart';
import 'llamadart_mapping.dart';

class _Chat {
  bool stopped = false;
  bool unloaded = false;
}

/// [LlmEngine] on llamadart (llama.cpp): Metal on an iOS device, CPU on the
/// simulator. Nothing outside this file and `llamadart_mapping.dart` imports
/// llamadart, so the runtime can be replaced.
class LlamadartEngine implements LlmEngine {
  final LlamaEngine _engine = LlamaEngine(LlamaBackend());
  _Chat? _active;

  @override
  bool get isLoaded => _engine.isReady;

  @override
  Future<void> load(ModelSpec spec) async {
    await unload();
    final projector = spec.projectorPath;
    await _guard(
      () => _engine.setModel(
        LlamaModel(
          ModelSource.path(spec.path),
          projector: projector == null ? null : ModelSource.path(projector),
        ),
        params: ModelParams(
          contextSize: spec.contextLength,
          gpuLayers: spec.gpuLayers ?? ModelParams.maxGpuLayers,
        ),
      ),
      loading: true,
    );
  }

  @override
  Future<void> unload() {
    _active?.unloaded = true;
    return _guard(_engine.unloadModel);
  }

  Future<void> dispose() => _engine.dispose();

  @override
  Stream<LlmEvent> chat(ChatRequest request) async* {
    _requireLoaded();
    if (_active != null) throw const LlmBusyFailure();
    final chat = _active = _Chat();
    try {
      yield* mapChunks(
        _engine.create(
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
        ),
        stopped: () => chat.stopped,
        unloaded: () => chat.unloaded || !isLoaded,
      );
    } finally {
      _active = null;
    }
  }

  @override
  Future<void> stop() async {
    final chat = _active;
    if (chat == null) return;
    chat.stopped = true;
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

  Future<T> _guard<T>(Future<T> Function() body, {bool loading = false}) async {
    try {
      return await body();
    } on Object catch (error, stack) {
      Error.throwWithStackTrace(mapLlamaError(error, loading: loading), stack);
    }
  }
}
