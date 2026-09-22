import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:cycle_travels/features/routes/waypoint_geocode.dart';
import 'package:cycle_travels/features/routes/waypoint_insert.dart';
import 'package:cycle_travels/features/routes/waypoint_map_style.dart';

void main() {
  const start = RouteWaypoint(lat: 51.0, lng: 4.0);
  const east = RouteWaypoint(lat: 51.0, lng: 4.2);
  const mid = RouteWaypoint(lat: 51.0, lng: 4.1);
  const fartherEast = RouteWaypoint(lat: 51.0, lng: 4.5);

  test('first waypoint inserts at 0', () {
    expect(cheapestInsertIndex(const [], start), 0);
  });

  test('second waypoint always appends', () {
    expect(cheapestInsertIndex(const [start], east), 1);
  });

  test('point on the line inserts between ends', () {
    expect(cheapestInsertIndex(const [start, east], mid), 1);
  });

  test('point past the end appends', () {
    expect(cheapestInsertIndex(const [start, east], fartherEast), 2);
  });

  test('shortens Mapbox reverse-geocode place names', () {
    expect(
      addressFromGeocodeJson({
        'features': [
          {
            'place_name': 'Korenmarkt 1, 9000 Gent, Belgium',
            'text': 'Korenmarkt 1',
          },
        ],
      }),
      'Korenmarkt 1, 9000 Gent',
    );
  });

  test('sample keeps the ends and caps the count', () {
    final line = [
      for (var i = 0; i < 10; i++) [i.toDouble(), 50.0],
    ];
    final sampled = sampleLngLats(line, 4);
    expect(sampled.length, 4);
    expect(sampled.first, [0, 50]);
    expect(sampled.last, [9, 50]);
  });

  test('waypoint labels', () {
    expect(waypointLabel(0, 1), 'Start');
    expect(waypointLabel(0, 2), 'Start');
    expect(waypointLabel(1, 2), 'End');
    expect(waypointLabel(1, 3), 'Via 1');
    expect(waypointLabel(2, 3), 'End');
    expect(waypointRole(0, 1), 'start');
    expect(waypointRole(0, 2), 'start');
    expect(waypointRole(1, 2), 'finish');
    expect(waypointRole(1, 3), 'via');
    expect(waypointRole(2, 3), 'finish');
  });

  test('geojson marks the first and last waypoints', () {
    const points = [
      RouteWaypoint(lat: 51.0, lng: 4.0),
      RouteWaypoint(lat: 51.1, lng: 4.1),
      RouteWaypoint(lat: 51.2, lng: 4.2),
    ];
    final geo = jsonDecode(WaypointMapStyle.pointsGeoJson(points)) as Map;
    final features = geo['features'] as List;
    expect((features[0] as Map)['properties']['role'], 'start');
    expect((features[1] as Map)['properties']['role'], 'via');
    expect((features[2] as Map)['properties']['role'], 'finish');
  });

  test('waypoint index from GeoJSON properties', () {
    expect(waypointIndexFromProperties({'i': 2}), 2);
    expect(waypointIndexFromProperties({'i': 3.0}), 3);
    expect(waypointIndexFromProperties({'i': '4'}), 4);
    expect(waypointIndexFromProperties({'n': 1}), isNull);
  });
}
