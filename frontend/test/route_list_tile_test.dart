import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:cycle_travels/features/rides/ride_list_tile.dart';
import 'package:cycle_travels/shared/services/route_builder_api_service.dart';
import 'package:cycle_travels/features/routes/elevation_profile_chart.dart';
import 'package:cycle_travels/features/routes/waypoint_insert.dart';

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

  test('distance axis ends on the ride and elevation stays above zero', () {
    final distance = distanceAxisTicks(0, 47320);
    expect(distance.first, 0);
    expect(distance.last, 47320);
    expect(formatDistanceTick(47320, 47320), '47 km');
    expect(formatDistanceTick(3200, 3200), '3.2 km');
    expect(distance.every((tick) => tick <= 47320), isTrue);

    final elevation = elevationYTicks(-12, 40);
    expect(elevation.every((tick) => tick >= 0), isTrue);
    expect(elevation.first, 0);
  });

  test('a close final distance label hides the tick before it', () {
    final indexes = visibleAxisLabelIndexes(const [
      (left: 0, right: 24),
      (left: 200, right: 250),
      (left: 248, right: 300),
    ]);
    expect(indexes, [0, 2]);
  });

  test('waypoint marks sit on the elevation profile', () {
    final marks = waypointMarksOnProfile(
      waypoints: const [
        RouteWaypoint(lat: 51.0, lng: 4.0),
        RouteWaypoint(lat: 51.05, lng: 4.1),
        RouteWaypoint(lat: 51.1, lng: 4.2),
      ],
      coordinates: const [
        [4.0, 51.0],
        [4.1, 51.05],
        [4.2, 51.1],
      ],
      profile: const [
        ElevationSample(distanceM: 0, elevationM: 10),
        ElevationSample(distanceM: 500, elevationM: 25),
        ElevationSample(distanceM: 1000, elevationM: 40),
      ],
    );
    expect(marks, hasLength(3));
    expect(marks.first.distanceM, closeTo(0, 1));
    expect(marks.last.distanceM, closeTo(1000, 1));
    expect(marks[1].distanceM, greaterThan(marks.first.distanceM));
    expect(marks[1].distanceM, lessThan(marks.last.distanceM));
  });

  testWidgets('elevation chart uses map start/finish icons', (tester) async {
    Future<void> pump({int? selected}) => tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ElevationProfileChart(
            showTitle: false,
            selectedWaypoint: selected,
            samples: const [
              ElevationSample(distanceM: 0, elevationM: 10),
              ElevationSample(distanceM: 500, elevationM: 25),
              ElevationSample(distanceM: 1000, elevationM: 40),
            ],
            waypoints: const [
              ElevationSample(distanceM: 0, elevationM: 10),
              ElevationSample(distanceM: 500, elevationM: 25),
              ElevationSample(distanceM: 1000, elevationM: 40),
            ],
          ),
        ),
      ),
    );

    // A via is a quiet dot until selected; start and finish always show icons.
    await pump();
    expect(find.byIcon(Icons.flag_rounded), findsOneWidget);
    expect(find.byIcon(Icons.sports_score_rounded), findsOneWidget);
    expect(find.text('2'), findsNothing);

    await pump(selected: 1);
    expect(find.text('2'), findsOneWidget);
    expect(find.text('1'), findsNothing);
    expect(find.text('3'), findsNothing);
  });

  testWidgets('tapping the elevation chart shows height and distance', (
    tester,
  ) async {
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

  testWidgets('detail chart keeps title and shows live values at the cursor', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: ElevationProfileChart(
            showTitle: false,
            samples: [
              ElevationSample(distanceM: 0, elevationM: 10),
              ElevationSample(distanceM: 1000, elevationM: 40),
            ],
          ),
        ),
      ),
    );

    expect(find.text('Elevation Profile'), findsNothing);

    final plot = find.byKey(const ValueKey('elevation-profile-plot'));
    final gesture = await tester.startGesture(tester.getCenter(plot));
    await tester.pump();
    expect(find.textContaining(' · '), findsOneWidget);

    await gesture.moveBy(const Offset(90, 0));
    await tester.pump();
    expect(find.textContaining(' · '), findsOneWidget);

    await gesture.up();
    await tester.pump();
    expect(find.textContaining(' · '), findsNothing);
  });

  testWidgets('linked chart keeps the cursor after the pointer lifts', (
    tester,
  ) async {
    double? dist;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              return ElevationProfileChart(
                showTitle: false,
                cursorDistanceM: dist,
                onCursor: (value) => setState(() => dist = value),
                samples: const [
                  ElevationSample(distanceM: 0, elevationM: 10),
                  ElevationSample(distanceM: 1000, elevationM: 40),
                ],
              );
            },
          ),
        ),
      ),
    );

    await tester.tap(find.byKey(const ValueKey('elevation-profile-plot')));
    await tester.pump();
    expect(find.textContaining(' · '), findsOneWidget);
    expect(dist, isNotNull);
  });

  testWidgets(
    'sideways elevation drag updates the cursor and skips page scroll',
    (tester) async {
      var dist = 0.0;
      var interacting = false;
      final controller = ScrollController();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CustomScrollView(
              controller: controller,
              slivers: [
                SliverToBoxAdapter(
                  child: ElevationProfileChart(
                    showTitle: false,
                    samples: const [
                      ElevationSample(distanceM: 0, elevationM: 10),
                      ElevationSample(distanceM: 1000, elevationM: 40),
                    ],
                    onCursor: (value) => dist = value,
                    onInteracting: (active) => interacting = active,
                  ),
                ),
                const SliverToBoxAdapter(child: SizedBox(height: 2400)),
              ],
            ),
          ),
        ),
      );

      final plot = find.byKey(const ValueKey('elevation-profile-plot'));
      await tester.timedDrag(
        plot,
        const Offset(90, 0),
        const Duration(milliseconds: 200),
      );
      await tester.pumpAndSettle();
      expect(controller.offset, 0);
      expect(dist, greaterThan(0));
      expect(interacting, isFalse);
    },
  );

  testWidgets('vertical drag on the elevation chart still scrolls the page', (
    tester,
  ) async {
    final controller = ScrollController();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CustomScrollView(
            controller: controller,
            slivers: [
              SliverToBoxAdapter(
                child: ElevationProfileChart(
                  samples: const [
                    ElevationSample(distanceM: 0, elevationM: 10),
                    ElevationSample(distanceM: 1000, elevationM: 40),
                  ],
                ),
              ),
              const SliverToBoxAdapter(child: SizedBox(height: 2400)),
            ],
          ),
        ),
      ),
    );

    await tester.timedDrag(
      find.byKey(const ValueKey('elevation-profile-plot')),
      const Offset(0, -120),
      const Duration(milliseconds: 200),
    );
    await tester.pumpAndSettle();
    expect(controller.offset, greaterThan(0));
  });
}
