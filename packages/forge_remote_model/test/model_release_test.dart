import 'package:flutter_test/flutter_test.dart';
import 'package:forge_remote_model/forge_remote_model.dart';

const _hash =
    '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef';

void main() {
  test('an empty value is no release', () {
    expect(ModelRelease.parse(''), isNull);
    expect(ModelRelease.parse('  '), isNull);
  });

  test('reads a release, its hash in lowercase', () {
    final release = ModelRelease.parse(
      '{"id":"sounds-2","path":"models/sounds-2.mlmodel",'
      '"sha256":"${_hash.toUpperCase()}"}',
    );
    expect(
      release,
      const ModelRelease(
        id: 'sounds-2',
        path: 'models/sounds-2.mlmodel',
        sha256: _hash,
      ),
    );
    expect(release!.fileName, 'sounds-2.mlmodel');
  });

  test('a path without an extension names the file by the id alone', () {
    const release = ModelRelease(id: 'a', path: 'models/blob', sha256: _hash);
    expect(release.fileName, 'a');
  });

  for (final value in [
    'not json',
    '[]',
    '{"id":"a","path":"m/a"}',
    '{"id":"../a","path":"m/a","sha256":"$_hash"}',
    '{"id":".a","path":"m/a","sha256":"$_hash"}',
    '{"id":"a","path":"m/a","sha256":"abc"}',
  ]) {
    test('refuses $value', () {
      expect(() => ModelRelease.parse(value), throwsFormatException);
    });
  }
}
