import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';

import 'package:cycle_travels/features/map/map_ride_info.dart';

void main() {
  setUp(() => Intl.defaultLocale = 'en_US');

  test('parses map feature properties and formats labels', () {
    final ride = MapRideInfo.fromProperties({
      'id': 'abc',
      'name': '  Morning loop  ',
      'sport_type': 'MountainBikeRide',
      'started_at': '2026-09-19T07:30:00',
      'distance_m': 42300,
      'duration_s': 8100,
      'elevation_m': 380.4,
    });

    expect(ride.id, 'abc');
    expect(ride.title, 'Morning loop');
    expect(ride.dateLabel, '19 Sep 2026');
    expect(ride.dateTimeLabel, '19 Sep 2026 · 07:30');
    expect(ride.sportLabel, 'Mtb');
    expect(
      MapRideInfo.fromProperties({'id': 'e', 'sport_type': 'EMountainBikeRide'})
          .sportLabel,
      'E-Mtb',
    );
    expect(ride.distanceLabel, '42 km');
    expect(ride.durationLabel, '2h 15m');
    expect(ride.elevationLabel, '380 m');
    expect(ride.statChips, ['42 km', '2h 15m', '380 m']);
  });

  test('falls back when fields are missing', () {
    final ride = MapRideInfo.fromProperties({'id': 'x'});
    expect(ride.title, 'Ride');
    expect(ride.metaChips, isEmpty);
    expect(ride.statChips, isEmpty);
  });
}
