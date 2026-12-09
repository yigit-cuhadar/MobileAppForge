import 'package:flutter_test/flutter_test.dart';
import 'package:forge_remote_assets/forge_remote_assets.dart';

const _hash =
    '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef';

void main() {
  test('reads an entry, its hash in lowercase', () {
    final asset = RemoteAsset.fromJson({
      'path': 'sounds/rain/rain_1.3f9a2c.ogg',
      'bytes': 42,
      'sha256': _hash.toUpperCase(),
    });
    expect(
      asset,
      RemoteAsset(
        path: 'sounds/rain/rain_1.3f9a2c.ogg',
        bytes: 42,
        sha256: _hash,
      ),
    );
    expect(asset.fileName, '$_hash.ogg');
  });

  test('a path without an extension names the file by the hash alone', () {
    final asset = RemoteAsset(path: 'sounds/blob', bytes: 1, sha256: _hash);
    expect(asset.fileName, _hash);
  });

  test('the constructor checks as fromJson does', () {
    expect(
      RemoteAsset(path: 'a', bytes: 1, sha256: _hash.toUpperCase()).sha256,
      _hash,
    );
    expect(
      () => RemoteAsset(path: 'a', bytes: 1, sha256: '../../x'),
      throwsFormatException,
    );
    expect(
      () => RemoteAsset(path: '../a', bytes: 1, sha256: _hash),
      throwsFormatException,
    );
    expect(
      () => RemoteAsset(path: 'a', bytes: -1, sha256: _hash),
      throwsFormatException,
    );
  });

  for (final json in <Object?>[
    'not a map',
    {'path': 'a', 'bytes': 1},
    {'path': 'a', 'bytes': 1.5, 'sha256': _hash},
    {'path': 'a', 'bytes': -1, 'sha256': _hash},
    {'path': '/a', 'bytes': 1, 'sha256': _hash},
    {'path': 'a/../b', 'bytes': 1, 'sha256': _hash},
    {'path': 'a//b', 'bytes': 1, 'sha256': _hash},
    {'path': '.a', 'bytes': 1, 'sha256': _hash},
    {'path': 'a', 'bytes': 1, 'sha256': 'abc'},
  ]) {
    test('refuses $json', () {
      expect(() => RemoteAsset.fromJson(json), throwsFormatException);
    });
  }
}
