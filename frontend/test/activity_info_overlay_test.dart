import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:cycle_travels/core/themes/app_theme.dart';
import 'package:cycle_travels/features/map/activity_info_overlay.dart';
import 'package:cycle_travels/features/map/map_ride_info.dart';
import 'package:cycle_travels/features/rides/ride_list_tile.dart';
import 'package:cycle_travels/features/rides/ride_media_stage.dart';
import 'package:cycle_travels/features/rides/ride_route_preview.dart';
import 'package:cycle_travels/shared/widgets/detail_screen_style.dart';

void main() {
  const ride = {
    'id': 'abc',
    'name': 'Canal ride',
    'started_at': '2026-09-19T07:30:00',
    'distance_m': 32000,
    'duration_s': 5400,
    'story_id': 'story-1',
    'story_title': 'Alps By Bike',
  };

  Future<void> pump(WidgetTester tester, ThemeData theme) {
    return tester.pumpWidget(
      MaterialApp(
        theme: theme,
        locale: const Locale('en', 'US'),
        supportedLocales: const [Locale('en', 'US')],
        home: Scaffold(
          body: Stack(
            children: [
              ActivityInfoOverlay(ride: MapRideInfo.fromProperties(ride)),
            ],
          ),
        ),
      ),
    );
  }

  testWidgets('map selection reuses the ride card without a route map', (
    tester,
  ) async {
    await pump(tester, AppTheme.lightTheme);
    expect(find.byType(RideListTile), findsOneWidget);
    expect(find.text('Canal ride'), findsOneWidget);
    expect(find.text('Alps By Bike'), findsOneWidget);
    expect(find.textContaining('19 Sep 2026'), findsOneWidget);
    expect(find.textContaining('32 km'), findsOneWidget);
    expect(find.textContaining('1h 30m'), findsOneWidget);
    expect(find.byType(RideRoutePreview), findsNothing);
    expect(find.byType(RideRouteMiniMap), findsNothing);
    expect(find.byTooltip('Close'), findsNothing);

    final lightCard = tester.widget<Card>(find.byType(Card));
    final lightTitle = tester.widget<Text>(find.text('Canal ride'));
    final lightStats = tester.widget<Text>(find.textContaining('32 km'));
    expect(lightCard.color, AppTheme.cardLight);
    expect(
      lightTitle.style?.color,
      DetailScreenPalette.textColor(tester.element(find.text('Canal ride'))),
    );
    expect(lightStats.style?.color, AppTheme.darkGreen);

    final tile = tester.getRect(find.byType(RideListTile));
    final screen = tester.getSize(find.byType(Scaffold));
    expect(tile.left, 16);
    expect(tile.right, screen.width - 76);
  });

  testWidgets('map selection shows the same media cutout as ride cards', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Stack(
            children: [
              ActivityInfoOverlay(
                ride: MapRideInfo.fromProperties({
                  ...ride,
                  'media_kind': 'video',
                }),
              ),
            ],
          ),
        ),
      ),
    );

    final mediaRect = tester.getRect(find.byKey(RideListTile.mediaKey));
    final tileRect = tester.getRect(find.byType(RideListTile));
    final frame = tester.widget<Container>(find.byKey(RideListTile.mediaKey));
    final decoration = frame.decoration! as BoxDecoration;
    expect(find.byType(RideRouteMiniMap), findsNothing);
    expect(mediaRect.width, closeTo(mediaRect.height, 1.5));
    expect(mediaRect.width, lessThanOrEqualTo(RideMediaStage.squareSize + 0.5));
    expect(mediaRect.right, closeTo(tileRect.right - 8, 1.5));
    expect(
      decoration.borderRadius,
      BorderRadius.circular(RideMediaStage.squareRadius),
    );
    expect(
      decoration.border,
      Border.all(color: Colors.white, width: RideMediaStage.squareBorder),
    );
  });

  testWidgets('map selection card matches ride card colors in the dark theme', (
    tester,
  ) async {
    await pump(tester, AppTheme.darkTheme);
    final darkCard = tester.widget<Card>(find.byType(Card));
    final darkTitle = tester.widget<Text>(find.text('Canal ride'));
    final darkStats = tester.widget<Text>(find.textContaining('32 km'));
    expect(darkCard.color, AppTheme.cardDark);
    expect(
      darkTitle.style?.color,
      DetailScreenPalette.textColor(tester.element(find.text('Canal ride'))),
    );
    expect(darkStats.style?.color, AppTheme.darkGreen);
  });
}
