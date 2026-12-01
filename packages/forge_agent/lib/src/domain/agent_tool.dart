import 'package:forge_llm/forge_llm.dart';

/// What a tool hands back: [text] goes to the model, [data] to the UI.
class ToolResult {
  const ToolResult(this.text, {this.data, this.isError = false});

  const ToolResult.error(String text) : this(text, isError: true);

  final String text;

  /// Structured result for the UI to draw; the model never sees it.
  final Object? data;
  final bool isError;
}

/// Something the agent may do. The app picks the tools it offers.
abstract interface class AgentTool {
  /// What the model sees; `spec.name` identifies the tool.
  ToolSpec get spec;

  /// True when the call changes something, so the user must approve it.
  bool get changesSomething;

  /// Runs the tool. A thrown exception becomes an error result.
  Future<ToolResult> call(Map<String, Object?> arguments);
}

/// A call waiting for the user's yes or no.
class ToolCallRequest {
  const ToolCallRequest({
    required this.id,
    required this.tool,
    required this.arguments,
  });

  final String id;
  final AgentTool tool;
  final Map<String, Object?> arguments;
}

/// Asks the user, usually with a sheet; true lets the call run.
typedef ApprovalHook = Future<bool> Function(ToolCallRequest request);
