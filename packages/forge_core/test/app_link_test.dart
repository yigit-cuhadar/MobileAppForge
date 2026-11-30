import 'package:forge_core/forge_core.dart';
import 'package:test/test.dart';

void main() {
  test('takes paths inside the app', () {
    for (final link in [
      '/',
      '/programs',
      '/programs/catalogue/p%201',
      '/exercises/list?muscle=chest',
      '/a' * (maxAppLinkLength ~/ 2),
    ]) {
      expect(isAppLink(link), isTrue, reason: link);
    }
  });

  test('refuses other hosts, schemes and odd characters', () {
    for (final link in [
      '',
      'programs',
      '//evil.com/x',
      r'/\evil.com',
      'https://evil.com',
      'javascript:alert(1)',
      '/a b',
      '/a\nb',
      '/a\u0000',
      r'/a\b',
      '/${'a' * maxAppLinkLength}',
    ]) {
      expect(isAppLink(link), isFalse, reason: link);
    }
  });
}
