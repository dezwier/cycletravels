/// Mapbox camera limits and public token (compile-time dart-define).
class MapConfig {
  MapConfig._();

  static const double initialZoom = 4.0;
  static const double minZoom = 2.0;
  static const double maxZoom = 18.0;

  /// Regional zoom when centering on the user from a far-out view.
  static const double locationZoom = 8.0;

  /// Overview zoom while placing waypoints in the route builder.
  static const double builderLocationZoom = initialZoom;

  /// Fallback when the user's location is unavailable. Belgium / Netherlands.
  static const double initialLat = 51.0;
  static const double initialLng = 4.0;

  /// Public Mapbox token (`pk.*`). Prefer `MAPBOX_ACCESS_TOKEN`; also accepts
  /// Mapbox's docs name `ACCESS_TOKEN`.
  static const String _mapboxAccessToken = String.fromEnvironment(
    'MAPBOX_ACCESS_TOKEN',
    defaultValue: '',
  );
  static const String _mapboxAccessTokenAlias = String.fromEnvironment(
    'ACCESS_TOKEN',
    defaultValue: '',
  );

  static const String mapboxStyleUri = 'mapbox://styles/mapbox/standard';

  static String get mapboxAccessToken {
    if (_mapboxAccessToken.isNotEmpty) return _mapboxAccessToken;
    return _mapboxAccessTokenAlias;
  }

  static bool get hasMapboxAccessToken => mapboxAccessToken.isNotEmpty;

  static double clampZoom(double zoom) => zoom.clamp(minZoom, maxZoom);
}
