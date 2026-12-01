import 'package:flutter_test/flutter_test.dart';
import 'package:forge_agent/forge_agent.dart';

void main() {
  group('evaluateExpression', () {
    test('precedence, parentheses and decimals', () {
      expect(evaluateExpression('1 + 2 * 3'), 7);
      expect(evaluateExpression('(1 + 2) * 3'), 9);
      expect(evaluateExpression('10 / 4'), 2.5);
      expect(evaluateExpression('0.1 + 0.25'), closeTo(0.35, 1e-12));
      expect(evaluateExpression('10 % 4'), 2);
    });

    test('power is right-associative and tighter than unary minus', () {
      expect(evaluateExpression('2 ^ 3 ^ 2'), 512);
      expect(evaluateExpression('-2 ^ 2'), -4);
      expect(evaluateExpression('2 ^ -1'), 0.5);
      expect(evaluateExpression('--3'), 3);
    });

    test('rejects what it cannot read', () {
      for (final bad in [
        '',
        '1 +',
        '(1',
        '1)',
        'abc',
        '1 2',
        '1..2',
        '2 ** 3',
      ]) {
        expect(
          () => evaluateExpression(bad),
          throwsFormatException,
          reason: bad,
        );
      }
    });

    test('rejects long and deeply nested input', () {
      expect(() => evaluateExpression('${'1+' * 500}1'), throwsFormatException);
      expect(evaluateExpression('${'(' * 50}1${')' * 50}'), 1);
      expect(
        () => evaluateExpression('${'(' * 150}1${')' * 150}'),
        throwsFormatException,
      );
      expect(() => evaluateExpression('${'-' * 200}1'), throwsFormatException);
    });

    test('rejects division by zero and non-finite results', () {
      expect(() => evaluateExpression('1 / 0'), throwsFormatException);
      expect(() => evaluateExpression('1 % 0'), throwsFormatException);
      expect(() => evaluateExpression('10 ^ 1000'), throwsFormatException);
    });
  });

  group('CalculatorTool', () {
    const tool = CalculatorTool();

    test('formats whole numbers without a fraction', () async {
      final result = await tool.call({'expression': '(12.5 + 3.5) * 4'});
      expect(result.text, '64');
      expect(result.isError, isFalse);
    });

    test('keeps fractions', () async {
      expect((await tool.call({'expression': '1/4'})).text, '0.25');
    });

    test('reports errors to the model', () async {
      expect((await tool.call({'expression': '1/0'})).isError, isTrue);
      expect((await tool.call({'expression': 5})).isError, isTrue);
      expect((await tool.call({})).isError, isTrue);
    });

    test('changes nothing', () => expect(tool.changesSomething, isFalse));
  });

  group('DateTimeTool', () {
    test('uses the injected clock', () async {
      final tool = DateTimeTool(now: () => DateTime(2026, 12, 1, 9, 5, 7));
      final result = await tool.call({});
      expect(result.text, startsWith('Tuesday 2026-12-01 09:05:07 UTC'));
      expect(result.text, contains('('));
      expect(result.data, DateTime(2026, 12, 1, 9, 5, 7));
    });
  });
}
