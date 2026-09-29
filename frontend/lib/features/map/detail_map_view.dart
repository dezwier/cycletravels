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

/// True when the open ride/route/travel needs its polyline drawn again.
///
/// A failed first paint must not be skipped just because the next publish
/// has the same geometry — otherwise the line stays missing.
bool detailMapNeedsPaint({
  required DetailMapView? previous,
  required DetailMapView next,
  required bool drawn,
}) {
  if (!drawn) return true;
  return detailMapContentChanged(previous, next);
}

bool detailMapContentChanged(DetailMapView? previous, DetailMapView next) {
  if (previous == null) return true;
  if (previous.routeColor != next.routeColor) return true;
  if (previous.selectedWaypoint != next.selectedWaypoint) return true;
  if (previous.waypoints.length != next.waypoints.length) return true;
  if (_focusKey(previous.focus) != _focusKey(next.focus)) return true;
  if (_lineKey(previous.fitLine) != _lineKey(next.fitLine)) return true;
  if (_boundsKey(previous.fitBounds) != _boundsKey(next.fitBounds)) {
    return true;
  }
  return _linesSignature(previous.lines) != _linesSignature(next.lines);
}

String _linesSignature(List<List<List<double>>> lines) {
  final parts = <String>[];
  for (final line in lines) {
    if (line.length < 2) continue;
    parts.add('${line.length}:${line.first[0]}:${line.last[1]}');
  }
  return parts.join('|');
}

String _boundsKey(DetailMapBounds? bounds) {
  if (bounds == null) return '';
  return '${bounds.minLng}:${bounds.minLat}:${bounds.maxLng}:${bounds.maxLat}';
}

String _lineKey(List<List<double>>? line) {
  if (line == null || line.length < 2) return '';
  return '${line.length}:${line.first[0]}:${line.last[1]}';
}

String _focusKey(List<double>? focus) {
  if (focus == null || focus.length < 2) return '';
  return '${focus[0].toStringAsFixed(5)},${focus[1].toStringAsFixed(5)}';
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
