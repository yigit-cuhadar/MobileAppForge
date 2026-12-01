import 'dart:async';
import 'dart:convert';

import 'package:forge_core/forge_core.dart';
import 'package:http/http.dart' as http;

import '../domain/agent_tool.dart';
import '../domain/mcp_client.dart';

const _protocolVersion = '2025-06-18';

/// An MCP client over Streamable HTTP: every message is a POST, answered
/// with JSON or with a server-sent event stream.
class HttpMcpClient implements McpClient {
  HttpMcpClient(
    this.url, {
    required this.clientName,
    this.clientVersion = '1.0.0',
    this.headers = const {},
    http.Client? client,
    this.timeout = const Duration(seconds: 30),
  }) : _http = client ?? http.Client();

  final Uri url;
  final String clientName;
  final String clientVersion;

  /// Sent with every request, e.g. `Authorization`.
  final Map<String, String> headers;
  final Duration timeout;
  final http.Client _http;

  String? _sessionId;
  String? _version;
  var _nextId = 0;

  @override
  Future<Result<void>> connect() => _guard(() async {
    _sessionId = null;
    _version = null;
    final result = await _request('initialize', {
      'protocolVersion': _protocolVersion,
      'capabilities': <String, Object?>{},
      'clientInfo': {'name': clientName, 'version': clientVersion},
    });
    _version = result['protocolVersion'] as String? ?? _protocolVersion;
    await _post({'jsonrpc': '2.0', 'method': 'notifications/initialized'});
  });

  @override
  Future<Result<List<McpToolInfo>>> listTools() => _guard(() async {
    final tools = <McpToolInfo>[];
    String? cursor;
    do {
      final result = await _request('tools/list', {'cursor': ?cursor});
      for (final tool in result['tools'] as List? ?? const []) {
        tool as Map;
        tools.add(
          McpToolInfo(
            name: tool['name'] as String,
            description: tool['description'] as String? ?? '',
            inputSchema:
                (tool['inputSchema'] as Map?)?.cast<String, Object?>() ??
                const {'type': 'object'},
          ),
        );
      }
      cursor = result['nextCursor'] as String?;
    } while (cursor != null);
    return tools;
  });

  @override
  Future<Result<ToolResult>> callTool(
    String name,
    Map<String, Object?> arguments,
  ) => _guard(() async {
    final result = await _request('tools/call', {
      'name': name,
      'arguments': arguments,
    });
    final structured = result['structuredContent'];
    final text = [
      for (final part in result['content'] as List? ?? const [])
        if (part is Map && part['type'] == 'text') part['text'] as String,
    ].join('\n');
    return ToolResult(
      text.isEmpty && structured != null ? jsonEncode(structured) : text,
      data: structured,
      isError: result['isError'] == true,
    );
  });

  @override
  Future<void> close() async {
    final session = _sessionId;
    if (session != null) {
      try {
        await _http
            .delete(url, headers: _headers())
            .timeout(const Duration(seconds: 5));
      } catch (_) {
        // The server ends idle sessions itself.
      }
    }
    _sessionId = null;
    _http.close();
  }

  Future<Result<T>> _guard<T>(Future<T> Function() body) => guard(
    body,
    mapper: (error) => switch (error) {
      http.ClientException() ||
      TimeoutException() => NetworkFailure('MCP server unreachable', error),
      _ => null,
    },
  );

  Map<String, String> _headers() => {
    ...headers,
    'Content-Type': 'application/json',
    'Accept': 'application/json, text/event-stream',
    'Mcp-Session-Id': ?_sessionId,
    'MCP-Protocol-Version': ?_version,
  };

  Future<Map<String, Object?>> _request(
    String method,
    Map<String, Object?> params,
  ) async {
    final id = ++_nextId;
    final response = await _post({
      'jsonrpc': '2.0',
      'id': id,
      'method': method,
      'params': params,
    });
    final message = _messageFor(id, response);
    final error = message['error'];
    if (error is Map) {
      throw McpFailure('${error['message'] ?? 'MCP error'}', cause: error);
    }
    return (message['result'] as Map?)?.cast<String, Object?>() ?? const {};
  }

  Future<http.Response> _post(Map<String, Object?> body) async {
    final response = await _http
        .post(url, headers: _headers(), body: jsonEncode(body))
        .timeout(timeout);
    _sessionId = response.headers['mcp-session-id'] ?? _sessionId;
    final status = response.statusCode;
    if (status == 401 || status == 403) {
      throw AuthFailure('MCP server refused access', code: 'mcp-$status');
    }
    if (status < 200 || status >= 300) {
      throw McpFailure('MCP server answered HTTP $status');
    }
    return response;
  }

  Map<String, Object?> _messageFor(int id, http.Response response) {
    final body = utf8.decode(response.bodyBytes);
    final type = response.headers['content-type'] ?? '';
    final messages = type.contains('text/event-stream')
        ? _sseData(body)
        : [body];
    for (final raw in messages) {
      final Object? decoded;
      try {
        decoded = jsonDecode(raw);
      } on FormatException catch (e) {
        throw McpFailure('MCP server sent invalid JSON', cause: e);
      }
      if (decoded is Map && decoded['id'] == id) {
        return decoded.cast<String, Object?>();
      }
    }
    throw const McpFailure('MCP server sent no answer');
  }

  /// The `data` of each event of a server-sent event stream.
  static List<String> _sseData(String body) {
    final events = <String>[];
    final data = <String>[];
    for (final line in const LineSplitter().convert(body)) {
      if (line.isEmpty) {
        if (data.isNotEmpty) events.add(data.join('\n'));
        data.clear();
      } else if (line.startsWith('data:')) {
        final value = line.substring(5);
        data.add(value.startsWith(' ') ? value.substring(1) : value);
      }
    }
    if (data.isNotEmpty) events.add(data.join('\n'));
    return events;
  }
}
