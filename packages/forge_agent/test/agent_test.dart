import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:forge_agent/forge_agent.dart';
import 'package:forge_llm/forge_llm.dart';

class _Tool implements AgentTool {
  _Tool(this.name, {this.changesSomething = false, this.onCall});

  final String name;
  @override
  final bool changesSomething;
  final Future<ToolResult> Function(Map<String, Object?>)? onCall;
  final calls = <Map<String, Object?>>[];

  @override
  ToolSpec get spec =>
      ToolSpec(name: name, description: name, parameters: const {});

  @override
  Future<ToolResult> call(Map<String, Object?> arguments) async {
    calls.add(arguments);
    return onCall?.call(arguments) ?? Future.value(ToolResult('$name done'));
  }
}

/// An engine that answers each chat from a script.
class _ScriptedEngine extends FakeLlmEngine {
  _ScriptedEngine(this.script) {
    load(const ModelSpec(path: 'x'));
  }

  final List<({List<String> tokens, List<ToolCallEvent> calls})> script;
  var _turn = 0;

  @override
  Stream<LlmEvent> chat(ChatRequest request) {
    final step = script[_turn < script.length ? _turn : script.length - 1];
    _turn++;
    tokens = step.tokens;
    toolCalls = step.calls;
    return super.chat(request);
  }
}

({List<String> tokens, List<ToolCallEvent> calls}) _turn(
  List<String> tokens, [
  List<ToolCallEvent> calls = const [],
]) => (tokens: tokens, calls: calls);

Future<List<AgentEvent>> _run(
  Agent agent,
  List<AgentTool> tools, {
  int stepLimit = 6,
}) => agent
    .run([const ChatMessage.user('hi')], tools: tools, stepLimit: stepLimit)
    .toList();

AgentDone _done(List<AgentEvent> events) => events.last as AgentDone;

void main() {
  late List<ToolCallRequest> asked;
  var answer = true;

  Agent agentFor(FakeLlmEngine engine, {Duration? timeout}) => Agent(
    engine,
    approve: (request) async {
      asked.add(request);
      return answer;
    },
    toolTimeout: timeout ?? const Duration(seconds: 30),
  );

  setUp(() {
    asked = [];
    answer = true;
  });

  test('a turn without tools answers', () async {
    final engine = _ScriptedEngine([
      _turn(['Hel', 'lo']),
    ]);
    final events = await _run(agentFor(engine), []);
    expect(events.whereType<AssistantText>().map((e) => e.delta), [
      'Hel',
      'lo',
    ]);
    final done = _done(events);
    expect(done.stopReason, AgentStopReason.answered);
    expect(done.stats.steps, 1);
    expect(done.newMessages.single.text, 'Hello');
  });

  test('a tool call, then an answer, with linked history', () async {
    final tool = _Tool('look');
    final engine = _ScriptedEngine([
      _turn(
        ['Checking'],
        [
          ToolCallEvent.json('look', {'q': 1}, id: 'a'),
        ],
      ),
      _turn(['Found it']),
    ]);
    final events = await _run(agentFor(engine), [tool]);

    expect(tool.calls, [
      {'q': 1},
    ]);
    expect(events.map((e) => e.runtimeType), [
      AssistantText,
      ToolCallStarted,
      ToolCallFinished,
      AssistantText,
      AgentDone,
    ]);
    expect(asked, isEmpty);
    final done = _done(events);
    expect(done.stopReason, AgentStopReason.answered);
    expect(done.stats.toolCalls, 1);
    expect(done.stats.steps, 2);

    final second = engine.requests[1].messages;
    expect(second.map((m) => m.role), [
      ChatRole.user,
      ChatRole.assistant,
      ChatRole.tool,
    ]);
    expect(second[1].text, 'Checking');
    expect(second[1].toolCalls.single.id, 'a');
    expect(second[2].callId, 'a');
    expect(second[2].toolName, 'look');
    expect(second[2].text, 'look done');
    expect(engine.requests[0].tools.single.name, 'look');
    expect(done.newMessages.map((m) => m.role), [
      ChatRole.assistant,
      ChatRole.tool,
      ChatRole.assistant,
    ]);
  });

  test('calls without an id get one, shared by call and result', () async {
    final engine = _ScriptedEngine([
      _turn([], [ToolCallEvent.json('look', {})]),
      _turn(['ok']),
    ]);
    await _run(agentFor(engine), [_Tool('look')]);
    final messages = engine.requests[1].messages;
    expect(messages[1].toolCalls.single.id, isNotNull);
    expect(messages[2].callId, messages[1].toolCalls.single.id);
  });

  test('a tool that changes something waits for approval', () async {
    final tool = _Tool('save', changesSomething: true);
    final engine = _ScriptedEngine([
      _turn([], [
        ToolCallEvent.json('save', {'n': 1}, id: 'a'),
      ]),
      _turn(['Saved']),
    ]);
    final events = await _run(agentFor(engine), [tool]);
    expect(asked.single.id, 'a');
    expect(asked.single.arguments, {'n': 1});
    expect(events.whereType<ToolCallAwaitingApproval>(), hasLength(1));
    expect(tool.calls, hasLength(1));
  });

  test('a denied call is not run and the model is told', () async {
    answer = false;
    final tool = _Tool('save', changesSomething: true);
    final engine = _ScriptedEngine([
      _turn([], [ToolCallEvent.json('save', {}, id: 'a')]),
      _turn(['Understood']),
    ]);
    final events = await _run(agentFor(engine), [tool]);
    expect(tool.calls, isEmpty);
    expect(events.whereType<ToolCallDenied>().single.id, 'a');
    expect(events.whereType<ToolCallFinished>(), isEmpty);
    final result = engine.requests[1].messages.last;
    expect(result.role, ChatRole.tool);
    expect(result.callId, 'a');
    expect(result.text, contains('declined'));
    expect(_done(events).stopReason, AgentStopReason.answered);
  });

  test('malformed arguments get an error result and a retry', () async {
    final tool = _Tool('look');
    final engine = _ScriptedEngine([
      _turn([], [const ToolCallEvent('look', '{oops', id: 'a')]),
      _turn([], [
        ToolCallEvent.json('look', {'q': 2}, id: 'b'),
      ]),
      _turn(['Done']),
    ]);
    final events = await _run(agentFor(engine), [tool]);
    final error = events.whereType<ToolCallFinished>().first.result;
    expect(error.isError, isTrue);
    expect(error.text, contains('valid JSON'));
    expect(tool.calls, [
      {'q': 2},
    ]);
    expect(_done(events).stats.steps, 3);
  });

  test('an unknown tool gets an error result', () async {
    final engine = _ScriptedEngine([
      _turn([], [ToolCallEvent.json('nope', {}, id: 'a')]),
      _turn(['Sorry']),
    ]);
    final events = await _run(agentFor(engine), [_Tool('look')]);
    final result = events.whereType<ToolCallFinished>().single.result;
    expect(result.isError, isTrue);
    expect(result.text, allOf(contains('nope'), contains('look')));
    expect(_done(events).stopReason, AgentStopReason.answered);
  });

  test('a throwing tool becomes an error result', () async {
    final tool = _Tool('look', onCall: (_) async => throw StateError('boom'));
    final engine = _ScriptedEngine([
      _turn([], [ToolCallEvent.json('look', {}, id: 'a')]),
      _turn(['ok']),
    ]);
    final events = await _run(agentFor(engine), [tool]);
    final result = events.whereType<ToolCallFinished>().single.result;
    expect(result.isError, isTrue);
    expect(result.text, contains('boom'));
  });

  test('a slow tool times out', () async {
    final tool = _Tool('look', onCall: (_) => Completer<ToolResult>().future);
    final engine = _ScriptedEngine([
      _turn([], [ToolCallEvent.json('look', {}, id: 'a')]),
      _turn(['ok']),
    ]);
    final events = await _run(
      agentFor(engine, timeout: const Duration(milliseconds: 20)),
      [tool],
    );
    expect(events.whereType<ToolCallFinished>().single.result.isError, isTrue);
  });

  test('tool calls of one turn run one after the other', () async {
    final log = <String>[];
    final tool = _Tool(
      'look',
      onCall: (args) async {
        log.add('start ${args['n']}');
        await Future<void>.delayed(const Duration(milliseconds: 10));
        log.add('end ${args['n']}');
        return const ToolResult('ok');
      },
    );
    final engine = _ScriptedEngine([
      _turn([], [
        ToolCallEvent.json('look', {'n': 1}, id: 'a'),
        ToolCallEvent.json('look', {'n': 2}, id: 'b'),
      ]),
      _turn(['ok']),
    ]);
    await _run(agentFor(engine), [tool]);
    expect(log, ['start 1', 'end 1', 'start 2', 'end 2']);
    expect(engine.requests[1].messages.map((m) => m.callId), [
      null,
      null,
      'a',
      'b',
    ]);
  });

  test('stops at the step limit', () async {
    final engine = _ScriptedEngine([
      _turn([], [ToolCallEvent.json('look', {}, id: 'a')]),
    ]);
    final events = await _run(agentFor(engine), [_Tool('look')], stepLimit: 3);
    final done = _done(events);
    expect(done.stopReason, AgentStopReason.stepLimit);
    expect(done.stats.steps, 3);
    expect(engine.requests, hasLength(3));
  });

  test('stop ends a run mid-stream as cancelled', () async {
    final engine = _ScriptedEngine([
      _turn(['a', 'b', 'c', 'd']),
    ])..eventDelay = const Duration(milliseconds: 10);
    final agent = agentFor(engine);
    final events = <AgentEvent>[];
    final finished = agent
        .run([const ChatMessage.user('hi')])
        .forEach(events.add);
    await Future<void>.delayed(const Duration(milliseconds: 25));
    await agent.stop();
    await finished;
    expect(_done(events).stopReason, AgentStopReason.cancelled);
    expect(events.whereType<AssistantText>().length, lessThan(4));
  });

  test('stop ends a run waiting for approval', () async {
    final completer = Completer<bool>();
    final engine = _ScriptedEngine([
      _turn([], [ToolCallEvent.json('save', {}, id: 'a')]),
    ]);
    final tool = _Tool('save', changesSomething: true);
    final agent = Agent(engine, approve: (_) => completer.future);
    final events = <AgentEvent>[];
    final finished = agent
        .run([const ChatMessage.user('hi')], tools: [tool])
        .forEach(events.add);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(events.last, isA<ToolCallAwaitingApproval>());
    await agent.stop();
    await finished;
    final done = _done(events);
    expect(done.stopReason, AgentStopReason.cancelled);
    expect(tool.calls, isEmpty);
    expect(done.newMessages.map((m) => m.role), [
      ChatRole.assistant,
      ChatRole.tool,
    ]);
    expect(done.newMessages.last.callId, 'a');
    expect(done.newMessages.last.text, 'Cancelled.');
  });

  test('a failure while calls wait leaves no dangling call', () async {
    final engine = _ScriptedEngine([
      _turn([], [ToolCallEvent.json('save', {}, id: 'a')]),
    ]);
    final agent = Agent(engine, approve: (_) async => throw StateError('x'));
    final events = await agent
        .run(
          [const ChatMessage.user('hi')],
          tools: [_Tool('save', changesSomething: true)],
        )
        .toList();
    final done = _done(events);
    expect(done.stopReason, AgentStopReason.failed);
    expect(done.newMessages.last.callId, 'a');
  });

  test('error results are marked for the model', () async {
    final engine = _ScriptedEngine([
      _turn([], [ToolCallEvent.json('nope', {}, id: 'a')]),
      _turn(['ok']),
    ]);
    await _run(agentFor(engine), []);
    expect(engine.requests[1].messages.last.text, startsWith('Error: '));
  });

  test('generated ids continue past those in the history', () async {
    final engine = _ScriptedEngine([
      _turn([], [ToolCallEvent.json('look', {})]),
      _turn(['ok']),
    ]);
    await agentFor(engine)
        .run(
          [
            const ChatMessage.user('hi'),
            ChatMessage.assistant(
              '',
              toolCalls: [ToolCallEvent.json('look', {}, id: 'call_4')],
            ),
            const ChatMessage.tool('x', name: 'look', callId: 'call_4'),
          ],
          tools: [_Tool('look')],
        )
        .toList();
    expect(engine.requests[1].messages[3].toolCalls.single.id, 'call_5');
  });

  test('an engine failure ends the run as failed', () async {
    final engine = FakeLlmEngine();
    await engine.load(const ModelSpec(path: 'x'));
    engine.failure = const LlmInferenceFailure('bad');
    final events = await _run(agentFor(engine), []);
    final done = _done(events);
    expect(done.stopReason, AgentStopReason.failed);
    expect(done.failure, isA<LlmInferenceFailure>());
  });
}
