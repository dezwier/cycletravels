import 'package:flutter_test/flutter_test.dart';

import 'package:cycle_travels/features/routes/route_along.dart';
import 'package:cycle_travels/shared/services/route_builder_api_service.dart';

void main() {
  test('pointAt interpolates along the line', () {
    final along = RouteAlong.fromLngLats(const [
      [4.0, 51.0],
      [4.0, 51.1],
    ]);
    expect(along, isNotNull);
    final mid = along!.pointAt(along.lengthM / 2)!;
    expect(mid[0], closeTo(4.0, 1e-6));
    expect(mid[1], closeTo(51.05, 1e-3));
  });

  test('nearest snaps an off-line point onto the route', () {
    final along = RouteAlong.fromLngLats(const [
      [4.0, 51.0],
      [4.2, 51.0],
    ]);
    final hit = along!.nearest(4.1, 51.02);
    expect(hit.lng, closeTo(4.1, 1e-3));
    expect(hit.lat, closeTo(51.0, 1e-3));
    expect(hit.distanceM, closeTo(along.lengthM / 2, along.lengthM * 0.05));
  });

  test('combined routes map a second ride onto the shared distance axis', () {
    final combined = CombinedRouteAlong.fromTracks(const [
      TrackDetail(
        id: 'a',
        kind: 'ride',
        name: 'A',
        coordinates: [
          [4.0, 51.0],
          [4.1, 51.0],
        ],
        elevationProfile: [
          ElevationSample(distanceM: 0, elevationM: 10),
          ElevationSample(distanceM: 100, elevationM: 20),
        ],
      ),
      TrackDetail(
        id: 'b',
        kind: 'ride',
        name: 'B',
        coordinates: [
          [5.0, 52.0],
          [5.1, 52.0],
        ],
        elevationProfile: [
          ElevationSample(distanceM: 0, elevationM: 5),
          ElevationSample(distanceM: 50, elevationM: 8),
        ],
      ),
    ]);
    final startB = combined.pointAt(100)!;
    expect(startB.lng, closeTo(5.0, 1e-3));
    expect(startB.lat, closeTo(52.0, 1e-3));
    expect(startB.elevationM, closeTo(5, 0.1));
    final tap = combined.cursorForTap(rideId: 'b', lng: 5.1, lat: 52.0)!;
    expect(tap.distanceM, closeTo(150, 1));
    expect(tap.lng, closeTo(5.1, 1e-3));
    expect(tap.elevationM, closeTo(8, 0.1));
  });

  test('combined distance follows each ride\'s recorded length', () {
    final combined = CombinedRouteAlong.fromTracks(const [
      TrackDetail(
        id: 'a',
        kind: 'ride',
        name: 'A',
        distanceM: 80,
        coordinates: [
          [4.0, 51.0],
          [4.1, 51.0],
        ],
        elevationProfile: [
          ElevationSample(distanceM: 0, elevationM: 10),
          ElevationSample(distanceM: 100, elevationM: 20),
        ],
      ),
      TrackDetail(
        id: 'b',
        kind: 'ride',
        name: 'B',
        distanceM: 40,
        coordinates: [
          [5.0, 52.0],
          [5.1, 52.0],
        ],
        elevationProfile: [
          ElevationSample(distanceM: 0, elevationM: 5),
          ElevationSample(distanceM: 50, elevationM: 8),
        ],
      ),
    ]);
    final startB = combined.pointAt(80)!;
    expect(startB.lng, closeTo(5.0, 1e-3));
    expect(startB.elevationM, closeTo(5, 0.1));
    final end = combined.pointAt(120)!;
    expect(end.lng, closeTo(5.1, 1e-3));
    expect(end.distanceM, 120);
  });
}
