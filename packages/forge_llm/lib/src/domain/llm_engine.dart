import 'llm_models.dart';

/// What to load. A model is a GGUF file already on the device.
class ModelSpec {
  const ModelSpec({
    required this.path,
    this.contextLength = 4096,
    this.gpuLayers,
    this.projectorPath,
  });

  final String path;
  final int contextLength;

  /// Layers to offload to the GPU; null lets the runtime decide.
  final int? gpuLayers;

  /// The multimodal projector (mmproj) that gives the model image input.
  final String? projectorPath;
}

/// A model running on the device. One model is loaded at a time; every
/// method except [load] needs one, and throws `LlmNotLoadedFailure`
/// without. All failures are `LlmFailure`s, thrown by futures and added as
/// errors by the [chat] stream.
abstract interface class LlmEngine {
  bool get isLoaded;

  /// Replaces the loaded model, unloading it first.
  Future<void> load(ModelSpec spec);

  Future<void> unload();

  /// Streams the answer: [TokenEvent]s and [ToolCallEvent]s, then one
  /// [DoneEvent]. Calling [stop] ends it early with `StopReason.cancelled`.
  /// One chat runs at a time (`LlmBusyFailure`); [load] or [unload] during
  /// one ends it with `LlmNotLoadedFailure`.
  Stream<LlmEvent> chat(ChatRequest request);

  /// Ends the running [chat], if any; without one it does nothing. The
  /// runtime cancels per engine, so it may also cancel an [embed] running at
  /// that moment.
  Future<void> stop();

  /// The model must be an embedding model, or one the runtime can embed with.
  Future<List<double>> embed(String text);

  Future<List<List<double>>> embedBatch(List<String> texts);

  Future<int> countTokens(String text);
}
