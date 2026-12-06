import 'place.dart';
import 'zone_table.g.dart';

/// The time zone estimate for the IANA zone [name] (such as
/// "Europe/Istanbul"): the coordinates of its main city in the time zone
/// database, or null for a zone it does not place (UTC, `Etc/*`).
Place? zonePlace(String name) => switch (zoneCoordinates[name]) {
  (final latitude, final longitude) => Place(
    latitude: latitude,
    longitude: longitude,
    source: PlaceSource.timeZone,
  ),
  null => null,
};
