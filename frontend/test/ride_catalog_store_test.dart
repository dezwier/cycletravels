import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:cycle_travels/features/rides/ride_catalog_store.dart';
import 'package:cycle_travels/features/rides/rides_filter.dart';
import 'package:cycle_travels/features/rides/rides_filter_store.dart';
import 'package:cycle_travels/shared/cache/app_cache.dart';
import 'package:cycle_travels/shared/cache/json_disk_cache.dart';
import 'package:cycle_travels/shared/services/auth_service.dart';

class _FakeRideSource implements RideCatalogSource {
  _FakeRideSource({this.list = const {}, this.map = const {}});

  Map<String, dynamic> list;
  Map<String, dynamic> map;
  DateTime? lastAfter;
  Map<String, dynamic>? lastListFilters;
  Map<String, dynamic>? lastMapFilters;
  int listCalls = 0;
  int mapCalls = 0;

  @override
  Future<Map<String, dynamic>> listActivities({
    int limit = 30,
    String? cursor,
    Map<String, dynamic>? filters,
  }) async {
    listCalls += 1;
    lastListFilters = filters;
    return list;
  }

  @override
  Future<Map<String, dynamic>> mapGeoJson({
    DateTime? after,
    Map<String, dynamic>? filters,
  }) async {
    mapCalls += 1;
    lastAfter = after;
    lastMapFilters = filters;
    return map;
  }
}

void main() {
  late Directory root;
  late AppCache cache;
  late _FakeRideSource source;
  late RidesFilterStore filters;
  late RideCatalogStore store;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    root = await Directory.systemTemp.createTemp('ride_catalog_');
    cache = AppCache(json: JsonDiskCache(root: root));
    source = _FakeRideSource(
      list: {
        'items': [
          {'id': 'ride-1', 'name': 'Canal', 'created_at': '2026-09-19T10:00:00Z'},
        ],
        'next_cursor': 'c1',
        'total': 1,
      },
      map: {
        'type': 'FeatureCollection',
        'features': [
          {
            'id': 'ride-1',
            'type': 'Feature',
            'properties': {
              'id': 'ride-1',
              'created_at': '2026-09-19T10:00:00.000Z',
            },
            'geometry': {
              'type': 'LineString',
              'coordinates': [
                [4.0, 51.0],
                [4.1, 51.1],
              ],
            },
          },
        ],
      },
    );
    filters = RidesFilterStore();
    filters.ready = true;
    store = RideCatalogStore.forTest(
      cache: cache,
      source: source,
      filters: filters,
    );
    await AuthService.login('user-1', accessToken: 'token');
  });

  tearDown(() async {
    store.dispose();
    await AuthService.logout();
    if (await root.exists()) await root.delete(recursive: true);
  });

  test('list totals cover the whole catalog and stay out of the cache until known', () {
    const unknown = RideListSnapshot(total: 30, items: []);
    expect(unknown.totalsKnown, isFalse);
    expect(unknown.toJson().containsKey('distance_m'), isFalse);

    final known = RideListSnapshot.fromJson({
      'items': [],
      'total': 486,
      'distance_m': 28420000,
      'duration_s': 1412 * 3600,
    });
    expect(known.totalsKnown, isTrue);
    expect(known.total, 486);
    expect(known.distanceM, 28420000);
    expect(known.toJson()['duration_s'], 1412 * 3600);
  });

  test('rideFilterCacheKey is stable and unique', () {
    expect(rideFilterCacheKey(const RidesFilter()), 'all');
    expect(
      rideFilterCacheKey(const RidesFilter(name: 'alps')),
      isNot(rideFilterCacheKey(const RidesFilter())),
    );
  });

  test('hydrate reads disk then refreshes from the network', () async {
    await cache.write('users/user-1/rides/list_all', {
      'items': [
        {'id': 'cached', 'name': 'Old'},
      ],
      'total': 1,
    });
    await cache.write('users/user-1/rides/map_all', {
      'features': [
        {
          'id': 'cached',
          'properties': {'id': 'cached', 'created_at': '2026-09-18T10:00:00Z'},
          'geometry': {
            'type': 'LineString',
            'coordinates': [
              [1.0, 2.0],
              [1.1, 2.1],
            ],
          },
        },
      ],
    });

    final seen = <String>[];
    store.addListener(() {
      if (store.listItems.isNotEmpty) {
        seen.add(store.listItems.first.ride.id);
      }
    });

    await store.hydrate();
    expect(seen.first, 'cached');
    expect(store.listItems.single.ride.id, 'ride-1');
    expect(store.listFetched, isTrue);
    expect(store.mapCache.featureById('ride-1'), isNotNull);
    expect(source.listCalls, 1);
    expect(source.mapCalls, 1);
  });

  test('incremental map merge passes after timestamp', () async {
    await store.hydrate();
    source.map = {
      'type': 'FeatureCollection',
      'features': [
        {
          'id': 'ride-2',
          'properties': {
            'id': 'ride-2',
            'created_at': '2026-09-20T12:00:00.000Z',
          },
          'geometry': {
            'type': 'LineString',
            'coordinates': [
              [5.0, 50.0],
              [5.1, 50.1],
            ],
          },
        },
      ],
    };
    await store.refreshMap(merge: true);
    expect(source.lastAfter, DateTime.parse('2026-09-19T10:00:00.000Z'));
    expect(store.mapCache.length, 2);
    expect(store.mapCache.featureById('ride-2'), isNotNull);
  });

  test('filter keys isolate cached geojson', () async {
    await store.hydrate();
    expect(await cache.read('users/user-1/rides/list_all'), isNotNull);

    final otherFilters = RidesFilterStore();
    otherFilters.ready = true;
    otherFilters.filter = const RidesFilter(name: 'alps');
    otherFilters.generation = 1;
    source.list = {
      'items': [
        {'id': 'alps-1', 'name': 'Pass'},
      ],
      'total': 1,
    };
    source.map = {'type': 'FeatureCollection', 'features': []};
    final other = RideCatalogStore.forTest(
      cache: cache,
      source: source,
      filters: otherFilters,
    );
    await other.hydrate();
    expect(other.listItems.single.ride.id, 'alps-1');
    expect(await cache.read('users/user-1/rides/list_all'), isNotNull);
    expect(
      await cache.read(
        'users/user-1/rides/list_${rideFilterCacheKey(otherFilters.filter)}',
      ),
      isNotNull,
    );
    other.dispose();
  });

  test('clearUser wipes the signed-in rider directory', () async {
    await store.hydrate();
    expect(await cache.read('users/user-1/rides/list_all'), isNotNull);
    await store.clearUser();
    expect(store.listItems, isEmpty);
    expect(store.mapCache.isEmpty, isTrue);
    expect(await cache.read('users/user-1/rides/list_all'), isNull);
  });
}
