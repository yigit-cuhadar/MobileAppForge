/// A tool-using agent over an on-device `LlmEngine`. [Agent.run] loops the
/// model and its tool calls and streams [AgentEvent]s for the UI; the
/// run ends with an [AgentDone] whose `newMessages` the app keeps in its
/// history.
///
/// A tool is an [AgentTool]; one with `changesSomething` waits for the
/// app's [ApprovalHook] (the UI's approval sheet) before it runs. Generic
/// tools: [CalculatorTool], [DateTimeTool]. Tools of remote MCP servers
/// (Streamable HTTP) come from `HttpMcpClient` and [loadMcpTools]; they ask
/// for approval unless the app says otherwise. App tools (calendar,
/// reminders, document search) implement [AgentTool] in the app.
///
/// Failures of the MCP client are `Result`s; a failed run ends with
/// `AgentStopReason.failed` and the `Failure`. No setup outside Dart.
library;

export 'src/data/calculator_tool.dart' show CalculatorTool, evaluateExpression;
export 'src/data/date_time_tool.dart';
export 'src/data/http_mcp_client.dart';
export 'src/domain/agent.dart';
export 'src/domain/agent_event.dart';
export 'src/domain/agent_tool.dart';
export 'src/domain/mcp_client.dart';
