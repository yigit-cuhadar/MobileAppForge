import 'place.dart';

/// The device's approximate location and its time zone. Nothing it reads
/// leaves the device. [DeviceLocator] is the real one.
abstract interface class Locator {
  /// The access as the system reports it without asking. On Android this
  /// stays [LocationAccess.askable] once refused for good, and on iOS
  /// while location is restricted: only [request] tells those apart, so
  /// an app keeps what it answered.
  Future<LocationAccess> access();

  /// Asks for location while the app is in use, approximate; the access
  /// after it, [LocationAccess.refused] when the system can no longer ask.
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
