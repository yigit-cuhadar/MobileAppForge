import 'package:forge_llm/forge_llm.dart';

import '../domain/agent_tool.dart';

/// The current date, time and time zone of the device.
class DateTimeTool implements AgentTool {
  const DateTimeTool({this.now = DateTime.now});

  /// The clock; tests set it.
  final DateTime Function() now;

  static const _weekdays = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];

  @override
  ToolSpec get spec => const ToolSpec(
    name: 'current_date_time',
    description: 'Gives the current date, weekday, time and time zone.',
    parameters: {'type': 'object', 'properties': {}},
  );

  @override
  bool get changesSomething => false;

  @override
  Future<ToolResult> call(Map<String, Object?> arguments) async {
    final time = now().toLocal();
    final offset = time.timeZoneOffset;
    final minutes = offset.inMinutes.abs();
    final sign = offset.isNegative ? '-' : '+';
    String two(int n) => n.toString().padLeft(2, '0');
    final text =
        '${_weekdays[time.weekday - 1]} ${time.year}-${two(time.month)}-'
        '${two(time.day)} ${two(time.hour)}:${two(time.minute)}:'
        '${two(time.second)} UTC$sign${two(minutes ~/ 60)}:${two(minutes % 60)}'
        ' (${time.timeZoneName})';
    return ToolResult(text, data: time);
  }
}
