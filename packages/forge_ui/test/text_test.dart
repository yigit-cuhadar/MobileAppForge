import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forge_ui/forge_ui.dart';

void main() {
  test('the formatter cuts to code units and puts the cursor last', () {
    String typed(String text, int max) => maxLengthFormatter(max)
        .formatEditUpdate(TextEditingValue.empty, TextEditingValue(text: text))
        .text;

    expect(typed('abc', 5), 'abc');
    expect(typed('a💪b', 2), 'a');
    expect(typed('a💪b', 3), 'a💪');
    final cut = maxLengthFormatter(2).formatEditUpdate(
      TextEditingValue.empty,
      const TextEditingValue(text: 'abc'),
    );
    expect(cut.selection, const TextSelection.collapsed(offset: 2));
  });

  test('reads numbers: empty is null, anything else not a number NaN', () {
    expect(readNumber('  '), isNull);
    expect(readNumber(' 2,5 '), 2.5);
    expect(readNumber('x')!.isNaN, isTrue);
    expect(readCount(''), isNull);
    expect(readCount('3'), 3);
    expect(readCount('2.5'), -1);
  });

  test('formats at most the given decimals, without trailing zeros', () {
    expect(formatDecimal(2.50, 2), '2.5');
    expect(formatDecimal(3, 1), '3');
    expect(formatDecimal(1.256, 2), '1.26');
    expect(formatDecimal(120, 0), '120');
  });
}
