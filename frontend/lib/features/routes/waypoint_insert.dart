import 'dart:math' as math;

const int maxRouteWaypoints = 20;

class RouteWaypoint {
  const RouteWaypoint({
    required this.lat,
    required this.lng,
    this.address,
    this.id = 0,
  });

  final double lat;
  final double lng;
  final String? address;
  final int id;

  List<double> get lngLat => [lng, lat];

  RouteWaypoint copyWith({
    double? lat,
    double? lng,
    String? address,
    int? id,
    bool clearAddress = false,
  }) {
    return RouteWaypoint(
      lat: lat ?? this.lat,
      lng: lng ?? this.lng,
      address: clearAddress ? null : address ?? this.address,
      id: id ?? this.id,
    );
  }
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

/// Waypoints to reopen a saved line in the builder.
///
/// A stored start and finish that sit on top of each other (a loop) are not
/// enough to rebuild the track. Sample the saved line instead.
List<List<double>> editWaypoints({
  required List<List<double>> stored,
  required List<List<double>> line,
  double? distanceM,
}) {
  final usable = [
    for (final point in stored)
      if (point.length >= 2) point,
  ];
  final track = [
    for (final point in line)
      if (point.length >= 2) point,
  ];
  if (track.length >= 2 &&
      storedWaypointsCollapse(usable, track, distanceM: distanceM)) {
    return sampleLngLats(track, maxRouteWaypoints);
  }
  if (usable.length >= 2) return usable;
  if (track.length >= 2) return sampleLngLats(track, maxRouteWaypoints);
  return usable;
}

/// True when two stored points are a short chord of a much longer line.
bool storedWaypointsCollapse(
  List<List<double>> stored,
  List<List<double>> line, {
  double? distanceM,
}) {
  if (stored.length != 2 || line.length < 3) return false;
  final start = _lngLat(stored.first);
  final finish = _lngLat(stored.last);
  if (start == null || finish == null) return false;
  final chord = haversineMeters(start, finish);
  final length = distanceM ?? polylineMeters(line);
  return length >= 1000 && chord < length * 0.25;
}

double polylineMeters(List<List<double>> points) {
  var total = 0.0;
  RouteWaypoint? previous;
  for (final point in points) {
    final current = _lngLat(point);
    if (current == null) continue;
    if (previous != null) total += haversineMeters(previous, current);
    previous = current;
  }
  return total;
}

RouteWaypoint? _lngLat(List<double> point) {
  if (point.length < 2) return null;
  return RouteWaypoint(lng: point[0], lat: point[1]);
}

/// Evenly sample a line down to [maxPoints], keeping the first and last points.
List<List<double>> sampleLngLats(List<List<double>> points, int maxPoints) {
  if (points.length <= maxPoints) return points;
  if (maxPoints < 2) return points.take(1).toList();
  final out = <List<double>>[];
  final last = maxPoints - 1;
  for (var i = 0; i < maxPoints; i++) {
    final index = (i * (points.length - 1) / last).round();
    out.add(points[index]);
  }
  return out;
}

/// Card badge for a via point: `2` … `n-1`. Start and finish keep icons.
String? waypointBadgeLabel(int index, int total) {
  if (index <= 0) return null;
  if (total > 1 && index == total - 1) return null;
  return '${index + 1}';
}

String waypointLabel(int index, int total) {
  if (index <= 0) return 'Start';
  if (total > 1 && index == total - 1) return 'End';
  return 'Via $index';
}

String waypointRole(int index, int total) {
  if (index <= 0) return 'start';
  if (total > 1 && index == total - 1) return 'finish';
  return 'via';
}

int? waypointIndexFromProperties(Map properties) {
  final raw = properties['i'];
  if (raw is int) return raw;
  if (raw is num) return raw.toInt();
  if (raw is String) return int.tryParse(raw);
  return null;
}
