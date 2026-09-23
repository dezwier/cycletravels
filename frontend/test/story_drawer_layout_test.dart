import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:cycle_travels/features/profiles/ride_stats.dart';
import 'package:cycle_travels/features/profiles/widgets/profile_stats_section.dart';
import 'package:cycle_travels/features/rides/ride_stat_metric_card.dart';
import 'package:cycle_travels/shared/widgets/pulse_placeholder.dart';
import 'package:cycle_travels/features/stories/story_detail_page.dart';
import 'package:cycle_travels/features/stories/story_hero_layout.dart';

void main() {
  test('map and stats cards use the same screen edge inset', () {
    expect(StoryHeroLayout.cardEdgeInset, 16);
  });

  test('banner is landscape 16:9 when the story has an image', () {
    expect(
      StoryHeroLayout.bannerHeight(width: 390, hasImage: true),
      closeTo(390 / 16 * 9, 1),
    );
    expect(StoryHeroLayout.bannerHeight(width: 390, hasImage: false), 0);
  });

  test('map height matches an equatorial route with 20px inset', () {
    const width = 240.0;
    const inset = StoryHeroLayout.mapRouteInset;
    final aspect = StoryHeroLayout.mercatorAspect(
      minLng: 0,
      minLat: 0,
      maxLng: 1,
      maxLat: 1,
    );
    expect(aspect, closeTo(1, 0.02));
    final height = StoryHeroLayout.mapHeightFor(
      mapWidth: width,
      mercatorAspect: aspect,
    );
    expect(height, closeTo(width, 4));
    expect((height - 2 * inset) / (width - 2 * inset), closeTo(aspect, 0.02));
  });

  test('east-west routes get a shorter map than north-south routes', () {
    const width = 320.0;
    final wide = StoryHeroLayout.mapHeightFor(
      mapWidth: width,
      mercatorAspect: StoryHeroLayout.mercatorAspect(
        minLng: 0,
        minLat: 0,
        maxLng: 4,
        maxLat: 1,
      ),
    );
    final tall = StoryHeroLayout.mapHeightFor(
      mapWidth: width,
      mercatorAspect: StoryHeroLayout.mercatorAspect(
        minLng: 0,
        minLat: 0,
        maxLng: 1,
        maxLat: 4,
      ),
    );
    expect(wide, lessThan(tall));
    expect(wide, width);
  });

  test('placeholder map is a full card, not a short strip', () {
    const width = 320.0;
    final height = StoryHeroLayout.placeholderMapHeight(width);
    expect(height, greaterThan(StoryHeroLayout.minMapHeight));
    expect(
      height,
      StoryHeroLayout.mapHeightFor(
        mapWidth: width,
        mercatorAspect: StoryHeroLayout.placeholderMercatorAspect,
      ),
    );
  });

  test('RidePeriodStats.fromRides matches profile aggregations', () {
    final stats = RidePeriodStats.fromRides([
      (
        startedAt: DateTime.utc(2026, 9, 19, 8),
        distanceM: 32000,
        durationS: 3600,
        elevationM: 400,
      ),
      (
        startedAt: DateTime.utc(2026, 9, 19, 16),
        distanceM: 18000,
        durationS: 1800,
        elevationM: 200,
      ),
      (
        startedAt: DateTime.utc(2026, 9, 20, 9),
        distanceM: 10000,
        durationS: 0,
        elevationM: 50,
      ),
    ]);
    expect(stats.trips, 3);
    expect(stats.km, 60.0);
    expect(stats.elevationM, 650.0);
    expect(stats.days, 2);
    expect(stats.durationS, 5400);
    expect(stats.avgKmh, 33.3);
  });

  testWidgets('stats grid shows the six profile metrics', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: RidePeriodStatsGrid(
            period: const RidePeriodStats(
              trips: 4,
              km: 128,
              elevationM: 1500,
              countries: 0,
              days: 3,
              tiles: 0,
              durationS: 7200,
              avgKmh: 18.5,
            ),
            cardColor: Colors.grey.shade100,
            textColor: Colors.black87,
            textSecondaryColor: Colors.black54,
          ),
        ),
      ),
    );

    expect(find.text('Trips'), findsOneWidget);
    expect(find.text('4'), findsOneWidget);
    expect(find.text('Distance'), findsOneWidget);
    expect(find.text('128 km'), findsOneWidget);
    expect(find.text('Elevation'), findsOneWidget);
    expect(find.text('Time'), findsOneWidget);
    expect(find.text('Avg km/h'), findsOneWidget);
    expect(find.text('Days'), findsOneWidget);
    expect(find.text('Countries'), findsNothing);
  });

  testWidgets('profile stats hide days, countries, and tiles', (tester) async {
    tester.view.physicalSize = const Size(390, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ProfileStatsSection(
            stats: RideStatsPayload.empty,
            cardColor: Colors.white,
            textColor: Colors.black87,
            textSecondaryColor: Colors.black54,
          ),
        ),
      ),
    );

    expect(find.text('Trips'), findsOneWidget);
    expect(find.text('Distance'), findsOneWidget);
    expect(find.text('Elevation'), findsOneWidget);
    expect(find.text('Time'), findsOneWidget);
    expect(find.text('Avg km/h'), findsOneWidget);
    expect(find.text('Days'), findsNothing);
    expect(find.text('Countries'), findsNothing);
    expect(find.text('Tiles'), findsNothing);
    expect(find.text('Additional'), findsNothing);
    expect(find.text('This year'), findsOneWidget);
    expect(find.text('All time'), findsNothing);
    expect(find.byType(Switch), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('This year')).dy,
      lessThan(tester.getTopLeft(find.byType(Switch)).dy),
    );
    expect(find.widgetWithText(TextButton, 'More'), findsOneWidget);

    await tester.tap(find.byType(Switch));
    await tester.pump();
    expect(find.text('This year'), findsNothing);
    expect(find.text('All time'), findsOneWidget);
  });

  testWidgets('profile stats pulse until the first numbers arrive', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ProfileStatsSection(
            stats: RideStatsPayload.empty,
            loading: true,
            cardColor: Colors.white,
            textColor: Colors.black87,
            textSecondaryColor: Colors.black54,
          ),
        ),
      ),
    );

    expect(find.byType(PulsePlaceholder), findsNWidgets(5));
    expect(find.text('0'), findsNothing);
    expect(find.text('0 km'), findsNothing);
    expect(find.text('0h'), findsNothing);
    expect(find.text('0 m'), findsNothing);
    expect(find.text('Trips'), findsOneWidget);
  });

  testWidgets('track stats grid shows distance, elevation, and time', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TrackStatsGrid(
            distanceM: 12000,
            durationS: 2400,
            elevationM: 80,
            isRoute: false,
            cardColor: Colors.grey.shade100,
            textColor: Colors.black87,
            textSecondaryColor: Colors.black54,
          ),
        ),
      ),
    );

    expect(find.text('Distance'), findsOneWidget);
    expect(find.text('12 km'), findsOneWidget);
    expect(find.text('Elevation'), findsOneWidget);
    expect(find.text('80 m'), findsOneWidget);
    expect(find.text('Elev loss'), findsNothing);
    expect(find.text('Time'), findsOneWidget);
    expect(find.text('Est. time'), findsNothing);
    expect(find.text('40m'), findsOneWidget);
  });

  testWidgets('route stats grid labels time as estimated', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TrackStatsGrid(
            distanceM: 5000,
            durationS: 900,
            elevationM: 40,
            isRoute: true,
            cardColor: Colors.grey.shade100,
            textColor: Colors.black87,
            textSecondaryColor: Colors.black54,
          ),
        ),
      ),
    );

    expect(find.text('Est. time'), findsOneWidget);
    expect(find.text('Time'), findsNothing);
  });

  test('StoryDetailRequest records the travel to open', () {
    StoryDetailRequest.show(
      'story-9',
      initialStoryData: const {'id': 'story-9'},
    );
    expect(StoryDetailRequest.storyId, 'story-9');
    expect(StoryDetailRequest.initialStoryData?['id'], 'story-9');
    StoryDetailRequest.storyId = null;
    StoryDetailRequest.initialStoryData = null;
    StoryDetailRequest.onDeleted = null;
  });

  test('story refresh keeps km and dates when GET omits them', () {
    final merged = mergeStoryPayload(
      {
        'id': 'story-1',
        'title': 'Alps',
        'distance_m': 248400,
        'first_activity_at': '2023-07-02T08:00:00Z',
        'last_activity_at': '2023-08-19T08:00:00Z',
      },
      {
        'id': 'story-1',
        'title': 'Alps By Bike',
        'summary': 'A long ride',
        'distance_m': null,
        'first_activity_at': null,
        'last_activity_at': null,
      },
    );
    expect(merged['title'], 'Alps By Bike');
    expect(merged['summary'], 'A long ride');
    expect(merged['distance_m'], 248400);
    expect(merged['first_activity_at'], '2023-07-02T08:00:00Z');
    expect(merged['last_activity_at'], '2023-08-19T08:00:00Z');
  });
}
