import 'package:forge_core/forge_core.dart';
import 'package:forge_llm/forge_llm.dart';

import 'agent_tool.dart';

/// A server answered with an error, or not as MCP says.
final class McpFailure extends Failure {
  const McpFailure(super.message, {super.cause});
}

/// One tool a server offers.
class McpToolInfo {
  const McpToolInfo({
    required this.name,
    required this.description,
    required this.inputSchema,
  });

  final String name;
  final String description;
  final Map<String, Object?> inputSchema;
}

/// A connection to one remote MCP server.
abstract interface class McpClient {
  /// Opens the session; call before the others.
  Future<Result<void>> connect();

  Future<Result<List<McpToolInfo>>> listTools();

  /// A tool that ran and reported an error is an [Ok] with `isError`.
  Future<Result<ToolResult>> callTool(
    String name,
    Map<String, Object?> arguments,
  );

  Future<void> close();
}

/// A server's tool as an [AgentTool].
class McpAgentTool implements AgentTool {
  McpAgentTool(this._client, this._info, {required this.changesSomething});

  final McpClient _client;
  final McpToolInfo _info;

  @override
  final bool changesSomething;

  @override
  ToolSpec get spec => ToolSpec(
    name: _info.name,
    description: _info.description,
    parameters: _info.inputSchema,
  );

  @override
  Future<ToolResult> call(Map<String, Object?> arguments) async =>
      (await _client.callTool(_info.name, arguments)).fold(
        (result) => result,
        (failure) => ToolResult.error(failure.message),
      );
}

/// Turns the tools of a connected [McpClient] into [AgentTool]s.
Future<Result<List<AgentTool>>> loadMcpTools(
  McpClient client, {
  bool Function(McpToolInfo tool)? changesSomething,
}) async => (await client.listTools()).map(
  (infos) => [
    for (final info in infos)
      McpAgentTool(
        client,
        info,
        changesSomething: changesSomething?.call(info) ?? true,
      ),
  ],
);
