import 'package:forge_core/forge_core.dart';
import 'package:get_it/get_it.dart';

import 'data/ios_memory_info.dart';
import 'data/llamadart_engine.dart';
import 'domain/llm_engine.dart';
import 'domain/memory_info.dart';

/// Registers [LlmEngine] (llamadart) as a lazy singleton, so one model is
/// loaded at a time, and [MemoryInfo].
class LlmModule implements FeatureModule {
  const LlmModule();

  @override
  void register(GetIt sl) {
    sl
      ..registerLazySingleton<LlamadartEngine>(
        LlamadartEngine.new,
        dispose: (engine) => engine.dispose(),
      )
      ..registerLazySingleton<LlmEngine>(() => sl<LlamadartEngine>())
      ..registerLazySingleton<MemoryInfo>(PlatformMemoryInfo.new);
  }
}
