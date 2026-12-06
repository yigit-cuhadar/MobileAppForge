import 'place.dart';

/// The device's approximate location and its time zone. Nothing it reads
/// leaves the device. [DeviceLocator] is the real one.
abstract interface class Locator {
  Future<LocationAccess> access();

  /// Asks for location while the app is in use, approximate; afterwards
  /// answers as [access].
  Future<LocationAccess> request();

  /// One approximate fix (iOS's reduced accuracy, Android's coarse
  /// location); throws when location is not allowed or no fix comes.
  Future<Place> approximateFix();

  /// The estimate from the device's time zone ([zonePlace]); null for a
  /// zone the time zone database does not place.
  Future<Place?> timeZonePlace();

  /// Opens the app's page in the system settings; whether it opened.
  Future<bool> openAppSettings();

  /// Opens the system's location settings, where location services are
  /// turned on; whether it opened.
  Future<bool> openLocationSettings();
}
