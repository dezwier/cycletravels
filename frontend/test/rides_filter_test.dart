import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:cycle_travels/features/rides/rides_filter.dart';
import 'package:cycle_travels/features/rides/rides_filter_store.dart';

void main() {
  test('query params omit unset ranges and map filters', () {
    final filter = RidesFilter(
      name: ' loop ',
      startedAfter: DateTime.utc(2026, 3, 1),
      minDistanceM: 10000,
      sportTypes: {'Ride', 'mtb'},
      storyIds: {'story-1'},
    );
    final params = filter.toQueryParameters();
    expect(params['name'], 'loop');
    expect(params['started_after'], '2026-03-01T00:00:00.000Z');
    expect(params['min_distance_m'], '10000.0');
    expect(params.containsKey('max_distance_m'), isFalse);
    expect(params.containsKey('started_before'), isFalse);
    expect(params['sport_type'], unorderedEquals(['Ride', 'mtb']));
    expect(params['story_id'], ['story-1']);
  });

  test('empty filter sends no query params', () {
    expect(const RidesFilter().toQueryParameters(), isEmpty);
    expect(const RidesFilter().hasActiveFilters, isFalse);
  });

  test('json roundtrip restores filter values', () {
    final original = RidesFilter(
      name: 'Hill',
      startedBefore: DateTime.utc(2026, 9, 19, 12),
      maxDurationS: 3600,
      sportTypes: {'MountainBikeRide'},
      storyIds: {'story-9'},
    );
    final restored = RidesFilter.fromJson(original.toJson());
    expect(restored.name, 'Hill');
    expect(restored.startedBefore, DateTime.utc(2026, 9, 19, 12));
    expect(restored.maxDurationS, 3600);
    expect(restored.sportTypes, {'MountainBikeRide'});
    expect(restored.storyIds, {'story-9'});
    expect(restored, original);
  });

  test('parses story facets from the filter payload', () {
    final facets = ActivityFacets.fromJson({
      'sport_types': ['Ride'],
      'stories': [
        {'id': 'story-1', 'title': 'Alps By Bike'},
        {'id': 'story-2', 'title': 'Coast Ride'},
      ],
    });
    expect(facets.stories.map((s) => s.title), ['Alps By Bike', 'Coast Ride']);
  });

  test('store shares filter updates with listeners', () async {
    SharedPreferences.setMockInitialValues({});
    final store = RidesFilterStore();
    await store.ensureLoaded();
    var ticks = 0;
    store.addListener(() => ticks++);
    const next = RidesFilter(name: 'Ardennes', minDistanceM: 40000);
    store.setFilter(next);
    expect(store.filter, next);
    expect(store.filter.hasActiveFilters, isTrue);
    expect(store.generation, 1);
    expect(ticks, 1);
    store.setFilter(next);
    expect(ticks, 1);
  });
}
