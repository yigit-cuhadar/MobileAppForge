import 'package:flutter_test/flutter_test.dart';
import 'package:forge_model_store/forge_model_store.dart';

import 'support/fixtures.dart';

void main() {
  // Needs 2000 bytes of memory and 1000 + 500 of disk.
  final entry = entryOf('m', projector: 'mm');

  FitVerdict fit(int? memory, int? disk) =>
      fitOf(entry, availableMemoryBytes: memory, freeDiskBytes: disk);

  test('fits with room to spare', () {
    expect(fit(3000, 10000), FitVerdict.fits);
  });

  test('is tight within 15% above the limit, fits from there', () {
    expect(fit(2000, 10000), FitVerdict.tight);
    expect(fit(2299, 10000), FitVerdict.tight);
    expect(fit(2300, 10000), FitVerdict.fits);
  });

  test('is too large below the limit', () {
    expect(fit(1999, 10000), FitVerdict.tooLarge);
    expect(fit(0, 10000), FitVerdict.tooLarge);
  });

  test('has no space when the files of all parts exceed the free disk', () {
    expect(fit(3000, 1499), FitVerdict.noSpace);
    expect(fit(3000, 1500), FitVerdict.fits);
  });

  test('too large wins over no space, no space over tight', () {
    expect(fit(1000, 100), FitVerdict.tooLarge);
    expect(fit(2000, 100), FitVerdict.noSpace);
  });

  test('is unknown when memory is unknown, unless the disk is short', () {
    expect(fit(null, 10000), FitVerdict.unknown);
    expect(fit(null, null), FitVerdict.unknown);
    expect(fit(null, 100), FitVerdict.noSpace);
  });

  test('an unknown disk never blocks', () {
    expect(fit(3000, null), FitVerdict.fits);
    expect(fit(2000, null), FitVerdict.tight);
  });
}
