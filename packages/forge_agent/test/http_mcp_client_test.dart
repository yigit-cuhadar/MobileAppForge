import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:forge_agent/forge_agent.dart';
import 'package:forge_core/forge_core.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

http.Response _json(Object body, {Map<String, String> headers = const {}}) =>
    http.Response(
      jsonEncode(body),
      200,
      headers: {'content-type': 'application/json', ...headers},
    );

http.Response _sse(Object body) => http.Response(
  'event: message\n'
  'data: {"jsonrpc":"2.0","method":"notifications/progress","params":{}}\n\n'
  'event: message\ndata: ${jsonEncode(body)}\n\n',
  200,
  headers: {'content-type': 'text/event-stream'},
);

void main() {
  late List<http.Request> requests;

  HttpMcpClient clientFor(
    http.Response Function(Map<String, Object?> body, http.Request request)
    handler,
  ) {
    requests = [];
    return HttpMcpClient(
      Uri.parse('https://mcp.test/mcp'),
      clientName: 'test',
      headers: {'Authorization': 'Bearer t'},
      client: MockClient((request) async {
        requests.add(request);
        final body = request.body.isEmpty
            ? <String, Object?>{}
            : (jsonDecode(request.body) as Map).cast<String, Object?>();
        return handler(body, request);
      }),
    );
  }

  http.Response initialize(Map<String, Object?> body) => _json(
    {
      'jsonrpc': '2.0',
      'id': body['id'],
      'result': {'protocolVersion': '2025-03-26', 'capabilities': {}},
    },
    headers: {'mcp-session-id': 'S1'},
  );

  test(
    'connect round-trips the session id and sends the auth header',
    () async {
      final client = clientFor((body, request) {
        if (body['method'] == 'initialize') return initialize(body);
        return http.Response('', 202);
      });
      expect((await client.connect()).isOk, isTrue);
      expect(requests, hasLength(2));
      expect(requests[0].headers['Authorization'], 'Bearer t');
      expect(requests[0].headers['Mcp-Session-Id'], isNull);
      expect(requests[1].headers['Mcp-Session-Id'], 'S1');
      expect(requests[1].headers['MCP-Protocol-Version'], '2025-03-26');
      expect(
        jsonDecode(requests[1].body)['method'],
        'notifications/initialized',
      );
      expect(jsonDecode(requests[1].body).containsKey('id'), isFalse);
    },
  );

  test('listTools reads a JSON answer and follows the cursor', () async {
    final client = clientFor((body, request) {
      final cursor = (body['params'] as Map)['cursor'];
      return _json({
        'jsonrpc': '2.0',
        'id': body['id'],
        'result': cursor == null
            ? {
                'tools': [
                  {
                    'name': 'a',
                    'description': 'Tool a',
                    'inputSchema': {'type': 'object'},
                  },
                ],
                'nextCursor': 'c2',
              }
            : {
                'tools': [
                  {'name': 'b'},
                ],
              },
      });
    });
    final tools = (await client.listTools()).valueOrNull!;
    expect(tools.map((t) => t.name), ['a', 'b']);
    expect(tools[0].description, 'Tool a');
    expect(tools[1].inputSchema, {'type': 'object'});
  });

  test('callTool reads an event stream answer', () async {
    final client = clientFor(
      (body, request) => _sse({
        'jsonrpc': '2.0',
        'id': body['id'],
        'result': {
          'content': [
            {'type': 'text', 'text': 'line 1'},
            {'type': 'image', 'data': 'x', 'mimeType': 'image/png'},
            {'type': 'text', 'text': 'line 2'},
          ],
          'structuredContent': {'n': 2},
        },
      }),
    );
    final result = (await client.callTool('t', {'q': 1})).valueOrNull!;
    expect(result.text, 'line 1\n[image: image/png]\nline 2');
    expect(result.data, {'n': 2});
    expect(result.isError, isFalse);
    final sent = jsonDecode(requests.single.body) as Map;
    expect(sent['method'], 'tools/call');
    expect(sent['params'], {
      'name': 't',
      'arguments': {'q': 1},
    });
  });

  test('other content parts are described for the model', () async {
    final client = clientFor(
      (body, request) => _json({
        'jsonrpc': '2.0',
        'id': body['id'],
        'result': {
          'content': [
            {
              'type': 'resource',
              'resource': {'uri': 'u', 'text': 'inline'},
            },
            {'type': 'resource_link', 'uri': 'file:///a', 'name': 'a'},
            {'type': 'image', 'data': 'x', 'mimeType': 'image/png'},
            {'type': 'audio', 'data': 'x', 'mimeType': 'audio/wav'},
          ],
        },
      }),
    );
    final result = (await client.callTool('t', {})).valueOrNull!;
    expect(
      result.text,
      'inline\na: file:///a\n[image: image/png]\n[audio: audio/wav]',
    );
  });

  test('empty and undecodable events are skipped', () async {
    final client = clientFor(
      (body, request) => http.Response(
        'data: \n\ndata: {broken\n\n'
        'data: ${jsonEncode({
          'jsonrpc': '2.0',
          'id': body['id'],
          'result': {'tools': []},
        })}\n\n',
        200,
        headers: {'content-type': 'text/event-stream'},
      ),
    );
    expect((await client.listTools()).valueOrNull, isEmpty);
  });

  test('a stream without the answer fails', () async {
    final client = clientFor(
      (body, request) => http.Response(
        'data: {broken\n\n',
        200,
        headers: {'content-type': 'text/event-stream'},
      ),
    );
    expect((await client.listTools()).failureOrNull, isA<McpFailure>());
  });

  test('an expired session connects again once and retries', () async {
    var sessions = 0;
    var expired = true;
    final client = clientFor((body, request) {
      if (body['method'] == 'initialize') {
        sessions++;
        return _json(
          {
            'jsonrpc': '2.0',
            'id': body['id'],
            'result': {'protocolVersion': '2025-03-26'},
          },
          headers: {'mcp-session-id': 'S$sessions'},
        );
      }
      if (body['method'] == 'tools/list') {
        if (expired && request.headers['Mcp-Session-Id'] == 'S1') {
          expired = false;
          return http.Response('', 404);
        }
        return _json({
          'jsonrpc': '2.0',
          'id': body['id'],
          'result': {'tools': []},
        });
      }
      return http.Response('', 202);
    });
    await client.connect();
    expect((await client.listTools()).isOk, isTrue);
    expect(sessions, 2);
    expect(requests.last.headers['Mcp-Session-Id'], 'S2');
  });

  test('a second 404 is a failure', () async {
    final client = clientFor((body, request) {
      if (body['method'] == 'initialize') return initialize(body);
      if (body['method'] == 'tools/list') return http.Response('', 404);
      return http.Response('', 202);
    });
    await client.connect();
    expect((await client.listTools()).failureOrNull, isA<McpFailure>());
  });

  test('a tool error stays a result', () async {
    final client = clientFor(
      (body, request) => _json({
        'jsonrpc': '2.0',
        'id': body['id'],
        'result': {
          'isError': true,
          'content': [
            {'type': 'text', 'text': 'no such city'},
          ],
        },
      }),
    );
    final result = (await client.callTool('t', {})).valueOrNull!;
    expect(result.isError, isTrue);
    expect(result.text, 'no such city');
  });

  test('a JSON-RPC error is an McpFailure', () async {
    final client = clientFor(
      (body, request) => _json({
        'jsonrpc': '2.0',
        'id': body['id'],
        'error': {'code': -32602, 'message': 'Unknown tool'},
      }),
    );
    final failure = (await client.callTool('t', {})).failureOrNull;
    expect(failure, isA<McpFailure>());
    expect(failure!.message, 'Unknown tool');
  });

  test('HTTP errors map to failures', () async {
    var status = 401;
    final client = clientFor((_, _) => http.Response('', status));
    expect((await client.listTools()).failureOrNull, isA<AuthFailure>());
    status = 500;
    expect((await client.listTools()).failureOrNull, isA<McpFailure>());
  });

  test('an unreachable server is a NetworkFailure', () async {
    final client = HttpMcpClient(
      Uri.parse('https://mcp.test/mcp'),
      clientName: 'test',
      client: MockClient((_) async => throw http.ClientException('down')),
    );
    expect((await client.connect()).failureOrNull, isA<NetworkFailure>());
  });

  test(
    'loadMcpTools asks approval by default and runs through the client',
    () async {
      final client = clientFor((body, request) {
        final method = body['method'];
        return _json({
          'jsonrpc': '2.0',
          'id': body['id'],
          'result': method == 'tools/list'
              ? {
                  'tools': [
                    {'name': 'read'},
                    {'name': 'write'},
                  ],
                }
              : {
                  'content': [
                    {'type': 'text', 'text': 'ok'},
                  ],
                },
        });
      });
      final all = (await loadMcpTools(client)).valueOrNull!;
      expect(all.every((t) => t.changesSomething), isTrue);

      final tools = (await loadMcpTools(
        client,
        changesSomething: (tool) => tool.name != 'read',
      )).valueOrNull!;
      expect(tools.map((t) => t.changesSomething), [false, true]);
      expect(tools.first.spec.name, 'read');
      expect((await tools.first.call({})).text, 'ok');
    },
  );

  test('close ends the session', () async {
    final client = clientFor((body, request) {
      if (request.method == 'DELETE') return http.Response('', 200);
      if (body['method'] == 'initialize') return initialize(body);
      return http.Response('', 202);
    });
    await client.connect();
    await client.close();
    expect(requests.last.method, 'DELETE');
    expect(requests.last.headers['Mcp-Session-Id'], 'S1');
  });
}
