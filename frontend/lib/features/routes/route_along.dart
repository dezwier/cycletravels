import 'dart:convert';

import '../../shared/services/route_builder_api_service.dart';
import 'track_combine.dart';
import 'waypoint_insert.dart';

class RouteCursor {
  const RouteCursor({
    required this.distanceM,
    required this.lng,
    required this.lat,
    this.elevationM,
    this.heartRateBpm,
    this.powerW,
    this.speedKmh,
  });

  final double distanceM;
  final double lng;
  final double lat;
  final double? elevationM;
  final double? heartRateBpm;
  final double? powerW;
  final double? speedKmh;

  List<double> get lngLat => [lng, lat];

  RouteCursor withSensors({
    double? heartRateBpm,
    double? powerW,
    double? speedKmh,
  }) {
    return RouteCursor(
      distanceM: distanceM,
      lng: lng,
      lat: lat,
      elevationM: elevationM,
      heartRateBpm: heartRateBpm ?? this.heartRateBpm,
      powerW: powerW ?? this.powerW,
      speedKmh: speedKmh ?? this.speedKmh,
    );
  }
}

/// Distance along a lng/lat line, plus nearest-point lookup.
class RouteAlong {
  RouteAlong._(this.points, this.along, this.lengthM);

  final List<List<double>> points;
  final List<double> along;
  final double lengthM;

  static const emptyGeoJson = '{"type":"FeatureCollection","features":[]}';

  static RouteAlong? fromLngLats(List<List<double>> coordinates) {
    final points = <List<double>>[
      for (final point in coordinates)
        if (point.length >= 2) [point[0], point[1]],
    ];
    if (points.length < 2) return null;
    final along = <double>[0];
    var total = 0.0;
    for (var i = 1; i < points.length; i++) {
      total += haversineMeters(
        RouteWaypoint(lat: points[i - 1][1], lng: points[i - 1][0]),
        RouteWaypoint(lat: points[i][1], lng: points[i][0]),
      );
      along.add(total);
    }
    return RouteAlong._(points, along, total);
  }

  static String pointGeoJson(List<double>? lngLat) {
    if (lngLat == null || lngLat.length < 2) return emptyGeoJson;
    return jsonEncode({
      'type': 'FeatureCollection',
      'features': [
        {
          'type': 'Feature',
          'properties': {},
          'geometry': {'type': 'Point', 'coordinates': lngLat},
        },
      ],
    });
  }

  List<double>? pointAt(double distanceM) {
    if (points.isEmpty) return null;
    if (lengthM <= 0) return points.first;
    final target = distanceM.clamp(0.0, lengthM);
    for (var i = 1; i < along.length; i++) {
      if (target <= along[i] || i == along.length - 1) {
        final span = along[i] - along[i - 1];
        final t = span <= 0
            ? 0.0
            : ((target - along[i - 1]) / span).clamp(0.0, 1.0);
        return [
          points[i - 1][0] + (points[i][0] - points[i - 1][0]) * t,
          points[i - 1][1] + (points[i][1] - points[i - 1][1]) * t,
        ];
      }
    }
    return points.last;
  }

  List<double>? pointAtProfileDistance(
    double profileDistanceM,
    double profileLengthM,
  ) {
    if (profileLengthM <= 0) return pointAt(0);
    return pointAt(profileDistanceM / profileLengthM * lengthM);
  }

  RouteCursor nearest(double lng, double lat) {
    var bestOff = double.infinity;
    var bestDist = 0.0;
    var bestLng = points.first[0];
    var bestLat = points.first[1];
    for (var i = 1; i < points.length; i++) {
      final hit = _project(lng, lat, points[i - 1], points[i]);
      if (hit.off < bestOff) {
        bestOff = hit.off;
        bestDist = along[i - 1] + hit.t * (along[i] - along[i - 1]);
        bestLng = hit.lng;
        bestLat = hit.lat;
      }
    }
    return RouteCursor(distanceM: bestDist, lng: bestLng, lat: bestLat);
  }

  RouteCursor? cursorForProfileDistance(
    double distanceM,
    List<ElevationSample> profile,
  ) {
    final start = profile.length >= 2 ? profile.first.distanceM : 0.0;
    final span = profile.length >= 2
        ? profile.last.distanceM - profile.first.distanceM
        : lengthM;
    final point = pointAtProfileDistance(distanceM - start, span);
    if (point == null) return null;
    return RouteCursor(
      distanceM: distanceM,
      lng: point[0],
      lat: point[1],
      elevationM: elevationAt(profile, distanceM),
    );
  }

  RouteCursor cursorForLngLat(
    double lng,
    double lat,
    List<ElevationSample> profile,
  ) {
    final hit = nearest(lng, lat);
    final start = profile.length >= 2 ? profile.first.distanceM : 0.0;
    final span = profile.length >= 2
        ? profile.last.distanceM - profile.first.distanceM
        : lengthM;
    final dist = start + (lengthM <= 0 ? 0.0 : hit.distanceM / lengthM * span);
    return RouteCursor(
      distanceM: dist,
      lng: hit.lng,
      lat: hit.lat,
      elevationM: elevationAt(profile, dist),
    );
  }
}

/// Concatenated rides, using the same distance axis as [combineElevationProfiles].
class CombinedRouteAlong {
  CombinedRouteAlong._(this._segments);

  final List<_RouteSegment> _segments;

  static CombinedRouteAlong fromTracks(Iterable<TrackDetail> details) {
    final segments = <_RouteSegment>[];
    var offset = 0.0;
    for (final detail in details) {
      final profile = alignElevationToDistance(
        detail.elevationProfile,
        detail.distanceM,
      );
      if (profile.length < 2) continue;
      final route = RouteAlong.fromLngLats(detail.coordinates);
      if (route == null) continue;
      final profileLengthM = profile.last.distanceM - profile.first.distanceM;
      segments.add(
        _RouteSegment(
          id: detail.id,
          route: route,
          offset: offset,
          profileLengthM: profileLengthM,
          profile: profile,
        ),
      );
      offset += profileLengthM;
    }
    return CombinedRouteAlong._(segments);
  }

  bool get isEmpty => _segments.isEmpty;

  RouteCursor? pointAt(double combinedDistanceM) {
    if (_segments.isEmpty) return null;
    for (var i = 0; i < _segments.length; i++) {
      final seg = _segments[i];
      final end = seg.offset + seg.profileLengthM;
      if (combinedDistanceM < end || i == _segments.length - 1) {
        final local = (combinedDistanceM - seg.offset).clamp(
          0.0,
          seg.profileLengthM,
        );
        final point = seg.route.pointAtProfileDistance(
          local,
          seg.profileLengthM,
        );
        if (point == null) return null;
        return RouteCursor(
          distanceM: combinedDistanceM,
          lng: point[0],
          lat: point[1],
          elevationM: elevationAt(
            seg.profile,
            seg.profile.first.distanceM + local,
          ),
        );
      }
    }
    return null;
  }

  RouteCursor? cursorForTap({
    required String rideId,
    required double lng,
    required double lat,
  }) {
    for (final seg in _segments) {
      if (seg.id != rideId) continue;
      final hit = seg.route.nearest(lng, lat);
      final localProfile = seg.profileLengthM <= 0 || seg.route.lengthM <= 0
          ? 0.0
          : hit.distanceM / seg.route.lengthM * seg.profileLengthM;
      return RouteCursor(
        distanceM: seg.offset + localProfile,
        lng: hit.lng,
        lat: hit.lat,
        elevationM: elevationAt(
          seg.profile,
          seg.profile.first.distanceM + localProfile,
        ),
      );
    }
    return null;
  }
}

class _RouteSegment {
  const _RouteSegment({
    required this.id,
    required this.route,
    required this.offset,
    required this.profileLengthM,
    required this.profile,
  });

  final String id;
  final RouteAlong route;
  final double offset;
  final double profileLengthM;
  final List<ElevationSample> profile;
}

({double lng, double lat, double t, double off}) _project(
  double lng,
  double lat,
  List<double> start,
  List<double> end,
) {
  final dx = end[0] - start[0];
  final dy = end[1] - start[1];
  final len2 = dx * dx + dy * dy;
  final t = len2 <= 0
      ? 0.0
      : (((lng - start[0]) * dx + (lat - start[1]) * dy) / len2).clamp(
          0.0,
          1.0,
        );
  final hitLng = start[0] + dx * t;
  final hitLat = start[1] + dy * t;
  final off = haversineMeters(
    RouteWaypoint(lat: lat, lng: lng),
    RouteWaypoint(lat: hitLat, lng: hitLng),
  );
  return (lng: hitLng, lat: hitLat, t: t, off: off);
}

double? elevationAt(List<ElevationSample> profile, double distanceM) {
  if (profile.isEmpty) return null;
  if (profile.length < 2) return profile.first.elevationM;
  final target = distanceM.clamp(
    profile.first.distanceM,
    profile.last.distanceM,
  );
  for (var i = 1; i < profile.length; i++) {
    final left = profile[i - 1];
    final right = profile[i];
    if (target <= right.distanceM || i == profile.length - 1) {
      final span = right.distanceM - left.distanceM;
      final t = span <= 0
          ? 0.0
          : ((target - left.distanceM) / span).clamp(0.0, 1.0);
      return left.elevationM + (right.elevationM - left.elevationM) * t;
    }
  }
  return profile.last.elevationM;
}
