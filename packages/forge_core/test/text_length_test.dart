import 'package:forge_core/forge_core.dart';
import 'package:test/test.dart';

void main() {
  test('drops the last character, never half a surrogate pair', () {
    expect(dropLastCharacter(''), '');
    expect(dropLastCharacter('ab'), 'a');
    expect(dropLastCharacter('a💪'), 'a');
  });

  test('cuts to code units, never half a surrogate pair', () {
    expect(cutToLength('abc', 5), 'abc');
    expect(cutToLength('a💪b', 2), 'a');
    expect(cutToLength('a💪b', 3), 'a💪');
  });
}
