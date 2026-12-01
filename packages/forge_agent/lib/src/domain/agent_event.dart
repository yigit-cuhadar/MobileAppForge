import 'package:forge_core/forge_core.dart';
import 'package:forge_llm/forge_llm.dart';

import 'agent_tool.dart';

class AgentStats {
  const AgentStats({
    required this.steps,
    required this.toolCalls,
    required this.completionTokens,
  });

  /// Model turns taken.
  final int steps;
  final int toolCalls;
  final int completionTokens;
}

enum AgentStopReason {
  /// The model answered without calling a tool.
  answered,

  /// The model was still calling tools after the step limit.
  stepLimit,

  /// `Agent.stop` was called.
  cancelled,

  /// The engine or the approval hook failed; see `AgentDone.failure`.
  failed,
}

/// What `Agent.run` streams to the UI; the last event is an [AgentDone].
sealed class AgentEvent {
  const AgentEvent();
}

final class AssistantText extends AgentEvent {
  const AssistantText(this.delta);

  final String delta;
}

final class ToolCallStarted extends AgentEvent {
  const ToolCallStarted(this.id, this.name, this.arguments);

  final String id;
  final String name;
  final Map<String, Object?> arguments;
}

/// Follows [ToolCallStarted] of a tool that changes something; the run
/// waits for the approval hook.
final class ToolCallAwaitingApproval extends AgentEvent {
  const ToolCallAwaitingApproval(this.id, this.name, this.arguments);

  final String id;
  final String name;
  final Map<String, Object?> arguments;
}

final class ToolCallFinished extends AgentEvent {
  const ToolCallFinished(this.id, this.result);

  final String id;
  final ToolResult result;
}

final class ToolCallDenied extends AgentEvent {
  const ToolCallDenied(this.id);

  final String id;
}

final class AgentDone extends AgentEvent {
  const AgentDone(
    this.stats,
    this.stopReason, {
    this.newMessages = const [],
    this.failure,
  });

  final AgentStats stats;
  final AgentStopReason stopReason;

  /// What the run added to the history (assistant turns and tool results),
  /// for the app to keep for the next run.
  final List<ChatMessage> newMessages;
  final Failure? failure;
}
