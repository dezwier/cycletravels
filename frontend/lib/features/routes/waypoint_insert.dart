import 'dart:math' as math;

const int maxRouteWaypoints = 20;

class RouteWaypoint {
  const RouteWaypoint({required this.lat, required this.lng});

  final double lat;
  final double lng;

  List<double> get lngLat => [lng, lat];
}

double haversineMeters(RouteWaypoint a, RouteWaypoint b) {
  const radiusM = 6371000.0;
  final lat1 = a.lat * math.pi / 180;
  final lat2 = b.lat * math.pi / 180;
  final dLat = (b.lat - a.lat) * math.pi / 180;
  final dLng = (b.lng - a.lng) * math.pi / 180;
  final h =
      math.sin(dLat / 2) * math.sin(dLat / 2) +
      math.cos(lat1) * math.cos(lat2) * math.sin(dLng / 2) * math.sin(dLng / 2);
  return 2 * radiusM * math.asin(math.sqrt(h));
}

/// Index in `1..waypoints.length` that adds [point] with the least extra
/// distance. Never inserts before the current start.
int cheapestInsertIndex(List<RouteWaypoint> waypoints, RouteWaypoint point) {
  if (waypoints.isEmpty) return 0;
  if (waypoints.length == 1) return 1;

  var bestIndex = waypoints.length;
  var bestCost = haversineMeters(waypoints.last, point);
  for (var i = 1; i < waypoints.length; i++) {
    final extra =
        haversineMeters(waypoints[i - 1], point) +
        haversineMeters(point, waypoints[i]) -
        haversineMeters(waypoints[i - 1], waypoints[i]);
    if (extra < bestCost) {
      bestCost = extra;
      bestIndex = i;
    }
  }
  return bestIndex;
}

String waypointLabel(int index, int total) {
  if (index <= 0) return 'Start';
  if (total > 1 && index == total - 1) return 'End';
  return 'Via $index';
}

int? waypointIndexFromProperties(Map<String, Object?> properties) {
  final raw = properties['i'];
  if (raw is int) return raw;
  if (raw is num) return raw.toInt();
  if (raw is String) return int.tryParse(raw);
  return null;
}
