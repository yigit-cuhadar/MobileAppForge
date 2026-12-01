import 'package:flutter_test/flutter_test.dart';
import 'package:forge_llm/forge_llm.dart';

void main() {
  late FakeLlmEngine engine;
  const request = ChatRequest(messages: [ChatMessage.user('hi there')]);

  setUp(() async {
    engine = FakeLlmEngine();
    await engine.load(const ModelSpec(path: 'm.gguf'));
  });

  test('streams the tokens, the tool calls, then the stats', () async {
    engine.toolCalls = [
      ToolCallEvent.json('now', {'zone': 'utc'}),
    ];
    final events = await engine.chat(request).toList();
    expect(events[0], isA<TokenEvent>().having((e) => e.text, 'text', 'Hello'));
    expect(events[2], isA<ToolCallEvent>());
    final done = events.last as DoneEvent;
    expect(done.stats.completionTokens, 3);
    expect(done.stats.promptTokens, 2);
    expect(done.stats.stopReason, StopReason.end);
    expect(engine.requests, [request]);
  });

  test('stop ends the chat with the cancelled reason', () async {
    engine.tokens = ['a', 'b', 'c', 'd'];
    final events = <LlmEvent>[];
    await for (final event in engine.chat(request)) {
      events.add(event);
      if (events.length == 1) await engine.stop();
    }
    expect(events.whereType<TokenEvent>(), hasLength(1));
    expect((events.last as DoneEvent).stats.stopReason, StopReason.cancelled);
  });

  test('a call without a loaded model throws LlmNotLoadedFailure', () async {
    await engine.unload();
    expect(engine.isLoaded, isFalse);
    expect(engine.chat(request).toList(), throwsA(isA<LlmNotLoadedFailure>()));
    expect(engine.embed('x'), throwsA(isA<LlmNotLoadedFailure>()));
  });

  test(
    'failure fails the load, leaving nothing loaded, and the rest',
    () async {
      engine.failure = const LlmLoadFailure('bad file');
      await expectLater(
        engine.load(const ModelSpec(path: 'x')),
        throwsA(isA<LlmLoadFailure>()),
      );
      expect(engine.isLoaded, isFalse);
      await engine.load(const ModelSpec(path: 'y')).catchError((_) {});
      engine.failure = null;
      await engine.load(const ModelSpec(path: 'y'));
      engine.failure = const LlmInferenceFailure('boom');
      expect(
        engine.chat(request).toList(),
        throwsA(isA<LlmInferenceFailure>()),
      );
      expect(engine.embed('x'), throwsA(isA<LlmInferenceFailure>()));
      expect(engine.embedBatch(['x']), throwsA(isA<LlmInferenceFailure>()));
      expect(engine.countTokens('x'), throwsA(isA<LlmInferenceFailure>()));
    },
  );

  test('failAfter fails the chat in the middle', () async {
    engine
      ..failure = const LlmInferenceFailure('boom')
      ..failAfter = 1;
    final events = <LlmEvent>[];
    await expectLater(
      engine.chat(request).forEach(events.add),
      throwsA(isA<LlmInferenceFailure>()),
    );
    expect(events, hasLength(1));
  });

  test('a second concurrent chat is busy', () async {
    engine.eventDelay = const Duration(milliseconds: 5);
    final first = engine.chat(request).toList();
    await Future<void>.delayed(Duration.zero);
    await expectLater(
      engine.chat(request).toList(),
      throwsA(isA<LlmBusyFailure>()),
    );
    await first;
    expect(await engine.chat(request).toList(), isNotEmpty);
  });

  test('unloading during a chat fails it', () async {
    engine.eventDelay = const Duration(milliseconds: 5);
    final chat = engine.chat(request).toList();
    await Future<void>.delayed(Duration.zero);
    await engine.unload();
    await expectLater(chat, throwsA(isA<LlmNotLoadedFailure>()));
  });

  test('stop without a chat does nothing to the next one', () async {
    await engine.stop();
    final done = (await engine.chat(request).toList()).last as DoneEvent;
    expect(done.stats.stopReason, StopReason.end);
  });

  test('embeddings are deterministic unit vectors', () async {
    final a = await engine.embed('apple');
    expect(a, await engine.embed('apple'));
    expect(a, isNot(await engine.embed('pear')));
    expect(a.fold<double>(0, (s, v) => s + v * v), closeTo(1, 1e-9));
    expect(await engine.embedBatch(['apple']), [a]);
    expect(await engine.embed(''), everyElement(0));
  });

  test('counts words as tokens', () async {
    expect(await engine.countTokens(' one  two three '), 3);
  });
}
