import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:cycle_travels/features/map/activity_info_overlay.dart';
import 'package:cycle_travels/features/map/map_ride_info.dart';
import 'package:cycle_travels/features/rides/ride_route_preview.dart';

void main() {
  testWidgets('shows ride name, stats and route contour without a close button',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en', 'US'),
        supportedLocales: const [Locale('en', 'US')],
        home: Scaffold(
          body: Stack(
            children: [
              ActivityInfoOverlay(
                ride: MapRideInfo.fromProperties({
                  'id': 'abc',
                  'name': 'Canal ride',
                  'started_at': '2026-09-19T07:30:00',
                  'distance_m': 32000,
                  'duration_s': 5400,
                  'story_id': 'story-1',
                  'story_title': 'Alps By Bike',
                }),
                preview: const [
                  [4.0, 51.0],
                  [4.1, 51.1],
                ],
                routeColor: '#E53935',
              ),
            ],
          ),
        ),
      ),
    );

    expect(find.text('Canal ride'), findsOneWidget);
    expect(find.text('Alps By Bike'), findsOneWidget);
    expect(find.text('19 Sep 2026'), findsOneWidget);
    expect(find.textContaining('32 km'), findsOneWidget);
    expect(find.textContaining('1h 30m'), findsOneWidget);
    expect(find.byType(RideRoutePreview), findsOneWidget);
    expect(find.byTooltip('Close'), findsNothing);

    final title = tester.getCenter(find.text('Canal ride'));
    final preview = tester.getCenter(find.byType(RideRoutePreview));
    final stats = tester.getCenter(find.textContaining('32 km'));
    expect(preview.dy, greaterThan(title.dy));
    expect(preview.dx, greaterThan(stats.dx));
  });
}
