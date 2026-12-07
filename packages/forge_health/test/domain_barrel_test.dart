import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:forge_health/domain.dart';

void main() {
  test('the domain barrel carries the models and the night builder', () {
    expect(buildNight(const [], DateTime(2026, 12, 6)), isNull);
    expect(SleepStage.rem.isStaged, isTrue);
  });

  test('the domain imports nothing but forge_core and itself', () {
    final imports =
        [
          File('lib/domain.dart'),
          ...Directory('lib/src/domain').listSync().whereType<File>(),
        ].expand(
          (file) => RegExp(
            r"^(?:import|export) '([^']+)'",
            multiLine: true,
          ).allMatches(file.readAsStringSync()).map((m) => m.group(1)!),
        );
    expect(
      imports.where(
        (uri) =>
            uri.startsWith('package:') &&
            uri != 'package:forge_core/forge_core.dart',
      ),
      isEmpty,
    );
  });
}
