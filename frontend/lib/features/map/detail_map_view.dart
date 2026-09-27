import '../routes/route_along.dart';
import '../routes/waypoint_insert.dart';

/// Geometry the main map draws while a ride, route, or travel drawer is open.
class DetailMapView {
  const DetailMapView({
    required this.lines,
    this.waypoints = const [],
    this.routeColor,
    this.cursor,
    this.selectedWaypoint,
    this.sheetHeight = 0,
    this.fitLine,
    this.fitBounds,
    this.focus,
  });

  final List<List<List<double>>> lines;
  final List<RouteWaypoint> waypoints;
  final String? routeColor;
  final RouteCursor? cursor;
  final int? selectedWaypoint;
  final double sheetHeight;

  /// When set, the camera frames this line instead of every line.
  final List<List<double>>? fitLine;

  /// Southwest and northeast of every ride, used to frame a whole travel.
  final DetailMapBounds? fitBounds;

  /// A single point to frame, as `[lng, lat]`.
  final List<double>? focus;
}

/// Inclusive longitude and latitude extent.
class DetailMapBounds {
  const DetailMapBounds({
    required this.minLng,
    required this.minLat,
    required this.maxLng,
    required this.maxLat,
  });

  final double minLng;
  final double minLat;
  final double maxLng;
  final double maxLat;
}
