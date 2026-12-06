import 'package:flutter/foundation.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:geolocator/geolocator.dart';

import 'locator.dart';
import 'place.dart';
import 'zone_places.dart';

/// [Locator] over geolocator and flutter_timezone.
class DeviceLocator implements Locator {
  const DeviceLocator();

  static const _wait = Duration(seconds: 20);

  @override
  Future<LocationAccess> access() async =>
      _access(await Geolocator.checkPermission());

  @override
  Future<LocationAccess> request() async =>
      _access(await Geolocator.requestPermission());

  Future<LocationAccess> _access(LocationPermission permission) async {
    if (!await Geolocator.isLocationServiceEnabled()) return LocationAccess.off;
    return switch (permission) {
      LocationPermission.whileInUse ||
      LocationPermission.always => LocationAccess.allowed,
      // On iOS "denied" is not asked yet; on Android the prompt shows
      // again until it is refused for good.
      LocationPermission.denied => LocationAccess.askable,
      LocationPermission.deniedForever ||
      LocationPermission.unableToDetermine => LocationAccess.refused,
    };
  }

  @override
  Future<Place> approximateFix() async {
    final settings = defaultTargetPlatform == TargetPlatform.iOS
        ? AppleSettings(accuracy: LocationAccuracy.reduced, timeLimit: _wait)
        : AndroidSettings(accuracy: LocationAccuracy.low, timeLimit: _wait);
    final position = await Geolocator.getCurrentPosition(
      locationSettings: settings,
    );
    return Place(
      latitude: position.latitude,
      longitude: position.longitude,
      source: PlaceSource.location,
    );
  }

  @override
  Future<Place?> timeZonePlace() async =>
      zonePlace((await FlutterTimezone.getLocalTimezone()).identifier);

  @override
  Future<bool> openAppSettings() => Geolocator.openAppSettings();

  @override
  Future<bool> openLocationSettings() => Geolocator.openLocationSettings();
}
