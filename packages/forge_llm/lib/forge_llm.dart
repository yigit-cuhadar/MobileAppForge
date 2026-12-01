/// Language models running on the device behind one [LlmEngine]: load a GGUF
/// file, stream a chat with tool calls and JSON-schema output, embed text and
/// count tokens. The runtime is llamadart (llama.cpp); only `LlamadartEngine`
/// knows it, so it can be replaced.
///
/// Register `LlmModule()`. Calls throw, and the chat stream errors with, an
/// `LlmFailure`; wrap them in `guard` where a `Result` is wanted. Stopping a
/// chat with `stop()` ends it with a `DoneEvent` whose reason is
/// `StopReason.cancelled`. Tests use `FakeLlmEngine`.
///
/// `MemoryInfo.availableMemoryBytes` tells, before a load, whether the model
/// fits (iOS only). Model files are downloaded and kept by the app.
library;

export 'src/data/fake_llm_engine.dart';
export 'src/data/ios_memory_info.dart';
export 'src/data/llamadart_engine.dart';
export 'src/domain/llm_engine.dart';
export 'src/domain/llm_failure.dart';
export 'src/domain/llm_models.dart';
export 'src/domain/memory_info.dart';
export 'src/llm_module.dart';
