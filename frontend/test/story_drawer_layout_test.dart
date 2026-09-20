import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:cycle_travels/features/profiles/ride_stats.dart';
import 'package:cycle_travels/features/rides/ride_stat_metric_card.dart';
import 'package:cycle_travels/features/stories/story_hero_layout.dart';

void main() {
  test('map card sits closer to the screen edge than the stats grid', () {
    expect(StoryHeroLayout.mapEdgeInset, isNot(StoryHeroLayout.statsEdgeInset));
    expect(
      StoryHeroLayout.mapEdgeInset,
      lessThan(StoryHeroLayout.statsEdgeInset),
    );
  });

  test('banner is landscape and leftover map is roughly square', () {
    const width = 390.0;
    const viewport = 700.0;
    final sizes = StoryHeroLayout.sizes(
      width: width,
      viewportHeight: viewport,
      hasImage: true,
    );
    expect(sizes.bannerHeight, closeTo(width / 16 * 9, 1));
    expect(sizes.bannerHeight + sizes.mapHeight, viewport);
    expect(sizes.mapHeight, greaterThan(width * 0.75));
    expect(sizes.bannerHeight, lessThan(sizes.mapHeight));
  });

  test('without an image the map fills the remaining viewport', () {
    final sizes = StoryHeroLayout.sizes(
      width: 390,
      viewportHeight: 700,
      hasImage: false,
    );
    expect(sizes.bannerHeight, 0);
    expect(sizes.mapHeight, 700);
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
}
