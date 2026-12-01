import 'dart:async';

import 'package:forge_core/forge_core.dart';
import 'package:forge_llm/forge_llm.dart';

import 'agent_event.dart';
import 'agent_tool.dart';

/// Runs the model with tools until it answers. Tool calls run one at a
/// time; those that change something wait for [approve].
class Agent {
  Agent(
    this._engine, {
    required this._approve,
    this.toolTimeout = const Duration(seconds: 45),
  });

  final LlmEngine _engine;
  final ApprovalHook _approve;

  /// How long one tool call may take. Longer than the 30 s of `HttpMcpClient`,
  /// so a slow MCP server answers with its own failure first.
  final Duration toolTimeout;

  Completer<void>? _stopped;

  /// Streams one run over [history], which must end with the user's turn.
  /// Each model turn is a step: a turn of calls only moves on to the next,
  /// until [stepLimit].
  Stream<AgentEvent> run(
    List<ChatMessage> history, {
    List<AgentTool> tools = const [],
    int stepLimit = 6,
  }) async* {
    if (_stopped != null) throw StateError('An agent run is already active');
    final stopped = _stopped = Completer<void>();
    final byName = {for (final tool in tools) tool.spec.name: tool};
    final specs = [for (final tool in tools) tool.spec];
    final messages = [...history];
    final added = <ChatMessage>[];
    var steps = 0;
    var toolCalls = 0;
    var completionTokens = 0;
    final pending = <ToolCallEvent>[];
    var anonymousCalls = 0;
    final numbered = RegExp(r'^call_(\d+)$');
    for (final message in history) {
      for (final id in [
        message.callId,
        for (final c in message.toolCalls) c.id,
      ]) {
        final n = id == null ? null : numbered.firstMatch(id)?.group(1);
        if (n != null && int.parse(n) > anonymousCalls) {
          anonymousCalls = int.parse(n);
        }
      }
    }

    void add(ChatMessage message) {
      messages.add(message);
      added.add(message);
      pending.removeWhere((call) => call.id == message.callId);
    }

    // A call left without a result would break the history of the next run.
    AgentDone done(AgentStopReason reason, {Failure? failure}) {
      for (final call in [...pending]) {
        add(ChatMessage.tool('Cancelled.', name: call.name, callId: call.id));
      }
      return AgentDone(
        AgentStats(
          steps: steps,
          toolCalls: toolCalls,
          completionTokens: completionTokens,
        ),
        reason,
        newMessages: List.unmodifiable(added),
        failure: failure,
      );
    }

    // Null when stop() came first.
    Future<T?> unlessStopped<T>(Future<T> future) =>
        Future.any<T?>([future, stopped.future.then((_) => null)]);

    try {
      while (steps < stepLimit) {
        steps++;
        final text = StringBuffer();
        final calls = <ToolCallEvent>[];
        await for (final event in _engine.chat(
          ChatRequest(messages: List.of(messages), tools: specs),
        )) {
          switch (event) {
            case TokenEvent(text: final delta):
              text.write(delta);
              yield AssistantText(delta);
            case ToolCallEvent(:final id, :final name, :final rawArguments):
              calls.add(
                ToolCallEvent(
                  name,
                  rawArguments,
                  id: id ?? 'call_${++anonymousCalls}',
                ),
              );
            case DoneEvent(:final stats):
              completionTokens += stats.completionTokens;
          }
        }
        if (stopped.isCompleted) {
          yield done(AgentStopReason.cancelled);
          return;
        }
        add(ChatMessage.assistant(text.toString(), toolCalls: calls));
        pending.addAll(calls);
        if (calls.isEmpty) {
          yield done(AgentStopReason.answered);
          return;
        }

        for (final call in calls) {
          final id = call.id!;
          final arguments = call.arguments;
          final tool = byName[call.name];
          toolCalls++;
          yield ToolCallStarted(id, call.name, arguments ?? const {});

          ToolResult? result;
          if (arguments == null) {
            result = const ToolResult.error(
              'The arguments are not a valid JSON object. '
              'Call the tool again with valid JSON.',
            );
          } else if (tool == null) {
            result = ToolResult.error(
              'Unknown tool "${call.name}". '
              'Available tools: ${byName.keys.join(', ')}.',
            );
          } else {
            var approved = true;
            if (tool.changesSomething) {
              yield ToolCallAwaitingApproval(id, call.name, arguments);
              approved =
                  await unlessStopped(
                    _approve(
                      ToolCallRequest(id: id, tool: tool, arguments: arguments),
                    ),
                  ) ??
                  false;
            }
            if (stopped.isCompleted) {
              yield done(AgentStopReason.cancelled);
              return;
            }
            if (approved) {
              result = await unlessStopped(_call(tool, arguments));
              if (result == null) {
                yield done(AgentStopReason.cancelled);
                return;
              }
            } else {
              yield ToolCallDenied(id);
              add(
                ChatMessage.tool(
                  'The user declined this action. Do not retry it.',
                  name: call.name,
                  callId: id,
                ),
              );
              continue;
            }
          }
          yield ToolCallFinished(id, result);
          add(
            ChatMessage.tool(
              result.isError ? 'Error: ${result.text}' : result.text,
              name: call.name,
              callId: id,
            ),
          );
        }
      }
      yield done(AgentStopReason.stepLimit);
    } catch (error) {
      yield done(
        AgentStopReason.failed,
        failure: error is Failure ? error : UnknownFailure('$error', error),
      );
    } finally {
      _stopped = null;
    }
  }

  /// Ends the running [run] with [AgentStopReason.cancelled].
  Future<void> stop() async {
    final stopped = _stopped;
    if (stopped == null || stopped.isCompleted) return;
    stopped.complete();
    await _engine.stop();
  }

  Future<ToolResult> _call(
    AgentTool tool,
    Map<String, Object?> arguments,
  ) async {
    try {
      return await tool.call(arguments).timeout(toolTimeout);
    } on TimeoutException {
      return const ToolResult.error(
        'The tool did not answer in time; it may still have run, '
        'do not retry without asking the user.',
      );
    } catch (error) {
      return ToolResult.error('The tool failed: $error');
    }
  }
}
