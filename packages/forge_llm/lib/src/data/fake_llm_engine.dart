import 'dart:math';

import '../domain/llm_engine.dart';
import '../domain/llm_failure.dart';
import '../domain/llm_models.dart';

class _Chat {
  bool stopped = false;
  bool unloaded = false;
}

/// An engine for tests and builds without a model. [chat] streams [tokens],
/// then [toolCalls], then a [DoneEvent]; the controls are plain fields.
class FakeLlmEngine implements LlmEngine {
  FakeLlmEngine({
    this.tokens = const ['Hello', ' world'],
    this.embeddingSize = 8,
  });

  /// What [chat] streams as [TokenEvent]s.
  List<String> tokens;

  /// What [chat] streams as [ToolCallEvent]s, after the tokens.
  List<ToolCallEvent> toolCalls = [];

  final int embeddingSize;

  /// Thrown by [load], [embed], [embedBatch] and [countTokens] until
  /// cleared. [chat] throws it before streaming, or, with [failAfter], in
  /// the middle.
  LlmFailure? failure;

  /// With [failure]: the number of events [chat] streams before it fails.
  int? failAfter;

  /// Waited before each event, so a test can [stop] mid-stream.
  Duration eventDelay = Duration.zero;

  final loadedSpecs = <ModelSpec>[];
  final requests = <ChatRequest>[];

  bool _loaded = false;
  _Chat? _active;

  @override
  bool get isLoaded => _loaded;

  @override
  Future<void> load(ModelSpec spec) async {
    await unload();
    if (failure != null) throw failure!;
    loadedSpecs.add(spec);
    _loaded = true;
  }

  @override
  Future<void> unload() async {
    _loaded = false;
    _active?.unloaded = true;
  }

  @override
  Stream<LlmEvent> chat(ChatRequest request) async* {
    _requireLoaded();
    if (_active != null) throw const LlmBusyFailure();
    final chat = _active = _Chat();
    try {
      if (failure != null && failAfter == null) throw failure!;
      requests.add(request);
      final events = <LlmEvent>[
        for (final token in tokens) TokenEvent(token),
        ...toolCalls,
      ];
      var streamed = 0;
      for (final event in events) {
        if (failure != null && streamed == failAfter) throw failure!;
        await Future<void>.delayed(eventDelay);
        if (chat.stopped || chat.unloaded) break;
        streamed++;
        yield event;
      }
      if (chat.unloaded && !chat.stopped) throw const LlmNotLoadedFailure();
      yield DoneEvent(
        AnswerStats(
          promptTokens: request.messages.fold(
            0,
            (sum, message) => sum + _words(message.text),
          ),
          completionTokens: streamed,
          timeToFirstToken: eventDelay,
          duration: eventDelay * streamed,
          stopReason: chat.stopped ? StopReason.cancelled : StopReason.end,
        ),
      );
    } finally {
      _active = null;
    }
  }

  @override
  Future<void> stop() async => _active?.stopped = true;

  /// A unit vector derived from the text: equal texts give equal vectors.
  @override
  Future<List<double>> embed(String text) async {
    _requireReady();
    final vector = List<double>.generate(embeddingSize, (i) {
      var sum = 0;
      for (final unit in text.codeUnits) {
        sum = (sum + unit * (i + 1)) % 997;
      }
      return sum.toDouble();
    });
    final norm = sqrt(vector.fold(0.0, (sum, v) => sum + v * v));
    return norm == 0 ? vector : [for (final v in vector) v / norm];
  }

  @override
  Future<List<List<double>>> embedBatch(List<String> texts) async => [
    for (final text in texts) await embed(text),
  ];

  /// Words, as a stand-in for tokens.
  @override
  Future<int> countTokens(String text) async {
    _requireReady();
    return _words(text);
  }

  void _requireLoaded() {
    if (!_loaded) throw const LlmNotLoadedFailure();
  }

  void _requireReady() {
    _requireLoaded();
    if (failure != null) throw failure!;
  }

  static int _words(String text) =>
      text.split(RegExp(r'\s+')).where((word) => word.isNotEmpty).length;
}
