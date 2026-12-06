import 'package:forge_core/forge_core.dart';

/// Where a [Place] comes from: a location fix, or the coordinates of the
/// device's time zone's main city, an estimate.
enum PlaceSource { location, timeZone }

/// A point on Earth in degrees, north and east positive.
class Place extends Equatable {
  const Place({
    required this.latitude,
    required this.longitude,
    required this.source,
  });

  final double latitude;
  final double longitude;
  final PlaceSource source;

  bool get estimated => source == PlaceSource.timeZone;

  @override
  List<Object?> get props => [latitude, longitude, source];
}

/// Whether the app may read the device's location: [allowed] while in
/// use; [askable] while the system will still show its prompt; [refused]
/// once only the app's page in the system settings can allow it; [off]
/// when location services are off on the device.
enum LocationAccess { allowed, askable, refused, off }
