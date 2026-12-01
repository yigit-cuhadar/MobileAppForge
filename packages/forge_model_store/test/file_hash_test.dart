import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:forge_model_store/src/data/file_hash.dart';

import 'support/fixtures.dart';

void main() {
  test('hashes a file the way sha256 does', () async {
    final dir = await Directory.systemTemp.createTemp('forge_hash');
    addTearDown(() => dir.delete(recursive: true));
    final small = File('${dir.path}/a')..writeAsStringSync('hello');
    final big = File('${dir.path}/b')..writeAsStringSync('0123456789' * 300000);

    expect(await sha256OfFile(small.path), sha256Of('hello'));
    expect(await sha256OfFile(big.path), sha256Of('0123456789' * 300000));
  });

  test('fails on a missing file', () async {
    await expectLater(sha256OfFile('/nonexistent/forge'), throwsA(anything));
  });
}
