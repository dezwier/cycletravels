import 'package:flutter_test/flutter_test.dart';

import 'package:cycle_travels/features/rides/rides_filter.dart';

void main() {
  test('query params omit unset ranges and map filters', () {
    final filter = RidesFilter(
      name: ' loop ',
      startedAfter: DateTime.utc(2026, 3, 1),
      minDistanceM: 10000,
      sportTypes: {'Ride', 'mtb'},
    );
    final params = filter.toQueryParameters();
    expect(params['name'], 'loop');
    expect(params['started_after'], '2026-03-01T00:00:00.000Z');
    expect(params['min_distance_m'], '10000.0');
    expect(params.containsKey('max_distance_m'), isFalse);
    expect(params.containsKey('started_before'), isFalse);
    expect(params['sport_type'], unorderedEquals(['Ride', 'mtb']));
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
    );
    final restored = RidesFilter.fromJson(original.toJson());
    expect(restored.name, 'Hill');
    expect(restored.startedBefore, DateTime.utc(2026, 9, 19, 12));
    expect(restored.maxDurationS, 3600);
    expect(restored.sportTypes, {'MountainBikeRide'});
  });
}
