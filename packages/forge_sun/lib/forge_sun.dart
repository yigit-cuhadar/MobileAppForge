/// Sunrise, sunset and civil twilight for a date and a place, computed on
/// the device by NOAA's solar calculator ([SunDay.on]); polar day and
/// night are reported in [SunDay.polar], never thrown. [MoonPhase.at]
/// gives the moon's lit fraction, its age through the month and the side
/// its lit limb is on, for an instant and a latitude.
///
/// The place is an approximate location fix or, without one, the time
/// zone's estimate: [zonePlace] gives the coordinates of an IANA zone's
/// main city from the time zone database's `zone.tab` and its links
/// (tzdb 2026f), bundled as a Dart table that `tool/generate_zones.dart`
/// writes. A [Place] says its [PlaceSource].
///
/// `import 'package:forge_sun/sun.dart'` is the pure Dart part, for a
/// domain layer. Register `SunModule()` for the [Locator] in `sl`
/// ([DeviceLocator], over geolocator and flutter_timezone): it reports
/// [LocationAccess] (see [Locator.access] for what only a request
/// tells), asks for location while in use, reads one
/// approximate fix and the device's time zone, and opens the settings.
///
/// Setup outside Dart, approximate location only:
/// - iOS `Info.plist`: `NSLocationWhenInUseUsageDescription` and
///   `NSLocationDefaultAccuracyReduced` set to true.
/// - Android manifest: `ACCESS_COARSE_LOCATION` alone, never
///   `ACCESS_FINE_LOCATION`, so only coarse location is asked for.
library;

export 'src/device_locator.dart';
export 'src/locator.dart';
export 'src/sun_module.dart';
export 'sun.dart';
