import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:cycle_travels/features/map/activity_info_overlay.dart';
import 'package:cycle_travels/features/map/map_ride_info.dart';

void main() {
  testWidgets('shows ride name and stats', (tester) async {
    var closed = false;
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
                }),
                onClose: () => closed = true,
              ),
            ],
          ),
        ),
      ),
    );

    expect(find.text('Canal ride'), findsOneWidget);
    expect(find.text('19 Sep 2026'), findsOneWidget);
    expect(find.textContaining('32 km'), findsOneWidget);
    expect(find.textContaining('1h 30m'), findsOneWidget);

    await tester.tap(find.byTooltip('Close'));
    expect(closed, isTrue);
  });
}
