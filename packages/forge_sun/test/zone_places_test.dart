import 'package:flutter_test/flutter_test.dart';
import 'package:forge_sun/sun.dart';

void main() {
  test('a zone of zone.tab is at its main city', () {
    expect(
      zonePlace('Europe/Istanbul'),
      const Place(
        latitude: 41.0167,
        longitude: 28.9667,
        source: PlaceSource.timeZone,
      ),
    );
  });

  test('seconds in the coordinates and southern, western signs', () {
    // +404251-0740023 and -3436-05827 in the file.
    expect(zonePlace('America/New_York')?.latitude, closeTo(40.7142, 1e-4));
    expect(zonePlace('America/New_York')?.longitude, closeTo(-74.0064, 1e-4));
    expect(
      zonePlace('America/Argentina/Buenos_Aires')?.longitude,
      closeTo(-58.45, 1e-4),
    );
    expect(zonePlace('America/Argentina/Buenos_Aires')?.latitude, -34.6);
  });

  test('a zone added since 2023 is placed', () {
    expect(zonePlace('America/Coyhaique')?.latitude, closeTo(-45.5667, 1e-4));
  });

  test('a country zone of zone.tab keeps its own city', () {
    // A link to Europe/Berlin in the database, Oslo in zone.tab.
    expect(zonePlace('Europe/Oslo')?.latitude, closeTo(59.9167, 1e-4));
  });

  test('an old name follows its link', () {
    expect(zonePlace('Asia/Calcutta'), zonePlace('Asia/Kolkata'));
    expect(zonePlace('Europe/Kiev'), zonePlace('Europe/Kyiv'));
    expect(zonePlace('Asia/Kolkata'), isNotNull);
  });

  test('a zone without a place has no estimate', () {
    expect(zonePlace('UTC'), isNull);
    expect(zonePlace('Etc/GMT+3'), isNull);
    expect(zonePlace('Mars/Olympus_Mons'), isNull);
  });
}
