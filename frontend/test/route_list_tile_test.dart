import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:cycle_travels/features/rides/ride_list_tile.dart';
import 'package:cycle_travels/shared/services/route_builder_api_service.dart';
import 'package:cycle_travels/features/routes/elevation_profile_chart.dart';

void main() {
  testWidgets('route json renders as an activity-style tile', (tester) async {
    final item = ActivityListItem.fromJson({
      'id': '11111111-1111-1111-1111-111111111111',
      'name': 'Canal loop',
      'distance_m': 12300,
      'duration_s': 2400,
      'elevation_m': 85,
      'preview': [
        [4.0, 51.0],
        [4.2, 51.1],
      ],
    });

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: RideListTile(item: item, showStory: false, onView: () {}),
        ),
      ),
    );

    expect(find.text('Canal loop'), findsOneWidget);
    expect(find.textContaining('12 km'), findsOneWidget);
    expect(find.byType(GridView), findsNothing);
  });

  testWidgets('elevation chart keeps a fixed height', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: ElevationProfileChart(
            samples: [
              ElevationSample(distanceM: 0, elevationM: 10),
              ElevationSample(distanceM: 1000, elevationM: 40),
            ],
          ),
        ),
      ),
    );
    expect(tester.getSize(find.byType(ElevationProfileChart)).height, 180);
    expect(find.text('Elevation Profile'), findsOneWidget);
  });

  test('axis ticks use even increments between the ends', () {
    expect(niceAxisTicks(0, 1000), containsAll([0, 200, 400, 600, 800, 1000]));
    expect(niceAxisTicks(10, 40).length, greaterThan(2));
    expect(niceAxisTicks(10, 40).first, lessThanOrEqualTo(10));
    expect(niceAxisTicks(10, 40).last, greaterThanOrEqualTo(40));
  });

  testWidgets('tapping the elevation chart shows height and distance', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: ElevationProfileChart(
            samples: [
              ElevationSample(distanceM: 0, elevationM: 10),
              ElevationSample(distanceM: 1000, elevationM: 40),
            ],
          ),
        ),
      ),
    );

    await tester.tap(find.byKey(const ValueKey('elevation-profile-plot')));
    await tester.pump();
    expect(find.text('Elevation Profile'), findsNothing);
    expect(find.textContaining(' · '), findsOneWidget);

    await tester.timedDrag(
      find.byKey(const ValueKey('elevation-profile-plot')),
      const Offset(90, 0),
      const Duration(milliseconds: 200),
    );
    await tester.pump();
    expect(find.textContaining(' · '), findsOneWidget);
  });
}
