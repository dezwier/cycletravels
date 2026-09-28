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
      MapRideInfo.fromProperties({
        'id': 'e',
        'sport_type': 'EMountainBikeRide',
      }).sportLabel,
      'E-Mtb',
    );
    expect(ride.distanceLabel, '42 km');
    expect(ride.durationLabel, '2h 15m');
    expect(ride.elevationLabel, '380 m');
    expect(ride.statChips, ['42 km', '2h 15m', '380 m']);
    expect(ride.hasCollection, isFalse);
  });

  test('parses assigned collection', () {
    final ride = MapRideInfo.fromProperties({
      'id': 'abc',
      'name': 'Canal ride',
      'story_id': 'story-1',
      'story_title': 'Alps By Bike',
    });
    expect(ride.storyId, 'story-1');
    expect(ride.storyTitle, 'Alps By Bike');
    expect(ride.hasCollection, isTrue);
  });

  test('parses cover media from map properties', () {
    final nested = MapRideInfo.fromProperties({
      'id': 'abc',
      'media': {
        'kind': 'image',
        'url': '/api/v1/activities/media/files/canal.jpg',
      },
    });
    final flat = MapRideInfo.fromProperties({
      'id': 'abc',
      'media_kind': 'video',
      'media_url': '/api/v1/activities/media/files/clip.mp4',
    });
    expect(nested.mediaKind, 'image');
    expect(nested.mediaUrl, '/api/v1/activities/media/files/canal.jpg');
    expect(flat.mediaKind, 'video');
    expect(flat.mediaUrl, '/api/v1/activities/media/files/clip.mp4');
  });

  test('falls back when fields are missing', () {
    final ride = MapRideInfo.fromProperties({'id': 'x'});
    expect(ride.title, 'Ride');
    expect(ride.metaChips, isEmpty);
    expect(ride.statChips, isEmpty);
  });
}
