import 'package:flutter_test/flutter_test.dart';
import 'package:forge_llm/forge_llm.dart';
import 'package:forge_llm/src/data/llamadart_mapping.dart';
import 'package:llamadart/llamadart.dart';

void main() {
  test('a tokens-per-second figure is completion tokens over duration', () {
    const stats = AnswerStats(
      promptTokens: 10,
      completionTokens: 30,
      timeToFirstToken: Duration(milliseconds: 200),
      duration: Duration(seconds: 2),
      stopReason: StopReason.end,
    );
    expect(stats.tokensPerSecond, 15);
    expect(
      const AnswerStats(
        promptTokens: 0,
        completionTokens: 0,
        timeToFirstToken: Duration.zero,
        duration: Duration.zero,
        stopReason: StopReason.end,
      ).tokensPerSecond,
      0,
    );
  });

  test('stop reasons', () {
    expect(stopReasonOf('length', stopped: false), StopReason.length);
    expect(stopReasonOf('stop', stopped: false), StopReason.end);
    expect(stopReasonOf(null, stopped: false), StopReason.end);
    expect(stopReasonOf('length', stopped: true), StopReason.cancelled);
  });

  test('tool arguments parse from JSON text, else are empty', () {
    expect(parseToolArguments('{"a": 1, "b": "x"}'), {'a': 1, 'b': 'x'});
    expect(parseToolArguments(''), isEmpty);
    expect(parseToolArguments('[1]'), isEmpty);
    expect(parseToolArguments('{"a":'), isEmpty);
  });

  test('errors map to failures', () {
    expect(
      mapLlamaError(LlamaModelException('bad gguf'), loading: true),
      isA<LlmLoadFailure>(),
    );
    expect(
      mapLlamaError(LlamaModelException('Failed to allocate buffer')),
      isA<LlmOutOfMemoryFailure>(),
    );
    expect(
      mapLlamaError(LlamaInferenceException('decode failed')),
      isA<LlmInferenceFailure>(),
    );
    expect(
      mapLlamaError(LlamaStateException('stopped')),
      isA<LlmCancelledFailure>(),
    );
    expect(mapLlamaError(StateError('x')), isA<LlmInferenceFailure>());
    const failure = LlmNotLoadedFailure();
    expect(mapLlamaError(failure), same(failure));
  });
}
