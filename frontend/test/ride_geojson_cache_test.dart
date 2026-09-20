import 'package:flutter_test/flutter_test.dart';

import 'package:cycle_travels/features/map/ride_geojson_cache.dart';

Map<String, dynamic> _feature(
  String id, {
  String? createdAt,
  String name = 'Ride',
  List<List<double>> coordinates = const [
    [4.0, 51.0],
    [4.1, 51.1],
  ],
}) {
  return {
    'type': 'Feature',
    'id': id,
    'properties': {'id': id, 'name': name, 'created_at': createdAt},
    'geometry': {'type': 'LineString', 'coordinates': coordinates},
  };
}

void main() {
  test('replace then merge by id keeps latest created_at', () {
    final cache = RideGeoJsonCache();
    cache.replace([
      _feature('a', createdAt: '2026-09-19T10:00:00.000Z'),
      _feature('b', createdAt: '2026-09-19T11:00:00.000Z'),
    ]);
    expect(cache.featureById('a')?['properties']['name'], 'Ride');
    expect(cache.features.length, 2);
    expect(cache.latestCreatedAt, DateTime.parse('2026-09-19T11:00:00.000Z'));

    cache.merge([
      _feature('b', createdAt: '2026-09-19T11:00:00.000Z', name: 'Updated'),
      _feature('c', createdAt: '2026-09-19T12:00:00.000Z'),
    ]);
    expect(cache.length, 3);
    expect(cache.latestCreatedAt, DateTime.parse('2026-09-19T12:00:00.000Z'));
    final names = cache
        .toGeoJson()['features']
        .map((f) => (f as Map)['properties']['name'])
        .toSet();
    expect(names, {'Ride', 'Updated'});
  });

  test('clear empties the collection', () {
    final cache = RideGeoJsonCache();
    cache.replace([_feature('a', createdAt: '2026-09-19T10:00:00.000Z')]);
    cache.clear();
    expect(cache.isEmpty, isTrue);
    expect(cache.featureById('a'), isNull);
    expect(cache.latestCreatedAt, isNull);
    expect(cache.toGeoJson()['features'], isEmpty);
  });

  test('widthScale undoes mercator compression at higher latitudes', () {
    expect(RideGeoJsonCache.widthScaleForLatitude(0), closeTo(1.0, 0.001));
    expect(RideGeoJsonCache.widthScaleForLatitude(60), closeTo(2.0, 0.001));
    expect(
      RideGeoJsonCache.widthScaleForLatitude(60),
      greaterThan(RideGeoJsonCache.widthScaleForLatitude(51)),
    );
  });

  test('merge stamps widthScale from ride latitude', () {
    final cache = RideGeoJsonCache();
    cache.replace([
      _feature(
        'north',
        coordinates: [
          [10.0, 60.0],
          [10.1, 60.1],
        ],
      ),
      _feature(
        'mid',
        coordinates: [
          [4.0, 51.0],
          [4.1, 51.1],
        ],
      ),
    ]);
    final north = cache.featureById('north')?['properties']['widthScale'];
    final mid = cache.featureById('mid')?['properties']['widthScale'];
    expect(north, closeTo(2.0, 0.05));
    expect(mid, closeTo(1.59, 0.05));
    expect(north, greaterThan(mid));
  });
}
