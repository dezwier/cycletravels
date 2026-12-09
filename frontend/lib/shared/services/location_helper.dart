import 'package:geolocator/geolocator.dart';

class LocationException implements Exception {
  const LocationException(this.message);

  final String message;

  @override
  String toString() => message;
}

class LocationFix {
  const LocationFix({required this.latitude, required this.longitude});

  final double latitude;
  final double longitude;
}

/// One-shot GPS fix for centering the map. No streaming or follow.
class LocationHelper {
  LocationHelper._();

  static const _freshLastKnown = Duration(minutes: 2);

  static Future<LocationFix> currentFix() async {
    final checks = await Future.wait([
      Geolocator.isLocationServiceEnabled(),
      Geolocator.checkPermission(),
    ]);
    final enabled = checks[0] as bool;
    var permission = checks[1] as LocationPermission;

    if (!enabled) {
      throw const LocationException('Location services are disabled.');
    }

    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied) {
      throw const LocationException('Location permission denied.');
    }
    if (permission == LocationPermission.deniedForever) {
      throw const LocationException(
        'Location permission is off. Enable it in Settings.',
      );
    }

    final lastKnown = await Geolocator.getLastKnownPosition();
    if (lastKnown != null && _isFresh(lastKnown)) {
      return LocationFix(
        latitude: lastKnown.latitude,
        longitude: lastKnown.longitude,
      );
    }

    try {
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.low, // Android only grants coarse location: it centres the map.
          timeLimit: Duration(seconds: 5),
        ),
      );
      return LocationFix(
        latitude: position.latitude,
        longitude: position.longitude,
      );
    } catch (_) {
      if (lastKnown != null) {
        return LocationFix(
          latitude: lastKnown.latitude,
          longitude: lastKnown.longitude,
        );
      }
      rethrow;
    }
  }

  static bool _isFresh(Position position) {
    return DateTime.now().difference(position.timestamp) <= _freshLastKnown;
  }
}
