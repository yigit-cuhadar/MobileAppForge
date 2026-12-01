import 'package:forge_core/forge_core.dart';

/// Why an engine call failed. The engine throws these (a [Failure] passes
/// through `guard` unchanged) and its chat stream ends with one as an error.
sealed class LlmFailure extends Failure {
  const LlmFailure(super.message, {super.cause});
}

/// The model file could not be loaded: missing, corrupt, unsupported.
final class LlmLoadFailure extends LlmFailure {
  const LlmLoadFailure(super.message, {super.cause});
}

/// The device lacked the memory the model needs. Detected from the runtime's
/// message, so a failure may still arrive as [LlmLoadFailure].
final class LlmOutOfMemoryFailure extends LlmFailure {
  const LlmOutOfMemoryFailure(super.message, {super.cause});
}

/// A call needed a loaded model and none was.
final class LlmNotLoadedFailure extends LlmFailure {
  const LlmNotLoadedFailure([super.message = 'No model is loaded']);
}

/// A load or embedding was stopped before it finished. A chat stopped with
/// `stop()` is not a failure: it ends with a `DoneEvent` of
/// `StopReason.cancelled`.
final class LlmCancelledFailure extends LlmFailure {
  const LlmCancelledFailure([super.message = 'Cancelled']);
}

/// The model loaded but a generation, embedding or tokenization failed.
final class LlmInferenceFailure extends LlmFailure {
  const LlmInferenceFailure(super.message, {super.cause});
}
