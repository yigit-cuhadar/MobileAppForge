import 'dart:math';

import 'package:forge_llm/forge_llm.dart';

import '../domain/agent_tool.dart';

/// Evaluates `+ - * / % ^`, parentheses, unary signs and decimals, with no
/// code evaluation. `^` is right-associative and binds tighter than a
/// unary minus, so `-2^2` is -4. Throws a [FormatException] on anything
/// else, on a division by zero, on a result that is not finite, on more
/// than 1000 characters and on nesting deeper than 100.
double evaluateExpression(String expression) {
  if (expression.length > _maxLength) {
    throw const FormatException('The expression is too long');
  }
  final parser = _Parser(expression);
  final value = parser.parse();
  if (!value.isFinite) throw const FormatException('The result is not finite');
  return value;
}

const _maxLength = 1000;
const _maxNesting = 100;

class _Parser {
  _Parser(this._source);

  final String _source;
  var _pos = 0;

  double parse() {
    final value = _sum();
    _skipSpace();
    if (_pos < _source.length) _fail('Unexpected "${_source[_pos]}"');
    return value;
  }

  double _sum() {
    var value = _product();
    while (true) {
      if (_eat('+')) {
        value += _product();
      } else if (_eat('-')) {
        value -= _product();
      } else {
        return value;
      }
    }
  }

  double _product() {
    var value = _unary();
    while (true) {
      if (_eat('*')) {
        value *= _unary();
      } else if (_eat('/')) {
        final divisor = _unary();
        if (divisor == 0) _fail('Division by zero');
        value /= divisor;
      } else if (_eat('%')) {
        final divisor = _unary();
        if (divisor == 0) _fail('Division by zero');
        value %= divisor;
      } else {
        return value;
      }
    }
  }

  var _depth = 0;

  // Every nesting (parenthesis, sign, exponent) passes through here.
  double _unary() {
    if (++_depth > _maxNesting + 1) _fail('The expression is nested too deep');
    try {
      if (_eat('-')) return -_unary();
      if (_eat('+')) return _unary();
      return _power();
    } finally {
      _depth--;
    }
  }

  double _power() {
    final base = _primary();
    return _eat('^') ? pow(base, _unary()).toDouble() : base;
  }

  double _primary() {
    if (_eat('(')) {
      final value = _sum();
      if (!_eat(')')) _fail('Missing ")"');
      return value;
    }
    _skipSpace();
    final start = _pos;
    while (_pos < _source.length && '0123456789.'.contains(_source[_pos])) {
      _pos++;
    }
    final number = double.tryParse(_source.substring(start, _pos));
    if (number == null) _fail('Expected a number at position ${start + 1}');
    return number;
  }

  bool _eat(String char) {
    _skipSpace();
    if (_pos < _source.length && _source[_pos] == char) {
      _pos++;
      return true;
    }
    return false;
  }

  void _skipSpace() {
    while (_pos < _source.length && _source[_pos].trim().isEmpty) {
      _pos++;
    }
  }

  Never _fail(String message) => throw FormatException(message);
}

/// Arithmetic the model should not do in its head.
class CalculatorTool implements AgentTool {
  const CalculatorTool();

  @override
  ToolSpec get spec => const ToolSpec(
    name: 'calculator',
    description:
        'Evaluates an arithmetic expression with + - * / % ^, parentheses '
        'and decimals, e.g. "(12.5 + 3) * 4".',
    parameters: {
      'type': 'object',
      'properties': {
        'expression': {'type': 'string', 'description': 'The expression'},
      },
      'required': ['expression'],
    },
  );

  @override
  bool get changesSomething => false;

  @override
  Future<ToolResult> call(Map<String, Object?> arguments) async {
    final expression = arguments['expression'];
    if (expression is! String) {
      return const ToolResult.error('"expression" must be a string.');
    }
    try {
      final value = evaluateExpression(expression);
      final text = value == value.truncateToDouble() && value.abs() < 1e15
          ? value.toInt().toString()
          : value.toString();
      return ToolResult(text, data: value);
    } on FormatException catch (e) {
      return ToolResult.error('Cannot evaluate: ${e.message}.');
    }
  }
}
