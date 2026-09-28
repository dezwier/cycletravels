import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:cycle_travels/core/themes/app_theme.dart';
import 'package:cycle_travels/features/map/map_ride_info.dart';
import 'package:cycle_travels/features/rides/ride_list_tile.dart';
import 'package:cycle_travels/features/rides/ride_route_preview.dart';

void main() {
  test('parses preview coordinates and story color', () {
    final item = ActivityListItem.fromJson({
      'id': 'ride-1',
      'name': 'Canal ride',
      'route_color': '#E53935',
      'story_id': 'story-1',
      'story_title': 'Alps By Bike',
      'preview': [
        [4.0, 51.0],
        [4.1, 51.1],
      ],
      'media': {
        'kind': 'image',
        'url': '/api/v1/activities/media/files/canal.jpg',
      },
    });
    expect(item.routeColor, '#E53935');
    expect(item.ride.storyTitle, 'Alps By Bike');
    expect(item.ride.hasCollection, isTrue);
    expect(item.preview, [
      [4.0, 51.0],
      [4.1, 51.1],
    ]);
    expect(item.mediaKind, 'image');
    expect(item.mediaUrl, '/api/v1/activities/media/files/canal.jpg');
    final roundTrip = ActivityListItem.fromJson(item.toJson());
    expect(roundTrip.ride.name, 'Canal ride');
    expect(roundTrip.mediaUrl, item.mediaUrl);
  });

  test('story rides sort oldest first', () {
    final newer = ActivityListItem(
      ride: MapRideInfo(
        id: 'b',
        name: 'Evening ride',
        startedAt: DateTime.utc(2026, 9, 20),
      ),
    );
    final older = ActivityListItem(
      ride: MapRideInfo(
        id: 'a',
        name: 'Morning ride',
        startedAt: DateTime.utc(2026, 9, 10),
      ),
    );
    final undated = ActivityListItem(
      ride: const MapRideInfo(id: 'c', name: 'No date'),
    );
    final items = [newer, undated, older]
      ..sort(ActivityListItem.compareOldestFirst);
    expect(items.map((item) => item.ride.id).toList(), ['a', 'b', 'c']);
  });

  testWidgets('tapping the card views the ride; checkbox still selects', (
    tester,
  ) async {
    var viewed = false;
    var selected = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: RideListTile(
            item: ActivityListItem(
              ride: const MapRideInfo(
                id: 'ride-1',
                name: 'Canal ride',
                storyId: 'story-1',
                storyTitle: 'Alps By Bike',
              ),
              routeColor: '#E53935',
              preview: const [
                [4.0, 51.0],
                [4.1, 51.1],
              ],
            ),
            onView: () => viewed = true,
            onToggleSelect: () => selected = true,
          ),
        ),
      ),
    );

    expect(find.text('View'), findsNothing);
    expect(find.byTooltip('View'), findsNothing);
    expect(find.byType(Checkbox), findsOneWidget);
    expect(find.byType(RideRoutePreview), findsOneWidget);
    expect(find.byType(RideRouteMiniMap), findsOneWidget);
    expect(find.byKey(RideListTile.mediaKey), findsNothing);
    expect(find.text('Alps By Bike'), findsOneWidget);

    final title = tester.getCenter(find.text('Canal ride'));
    final preview = tester.getCenter(find.byType(RideRoutePreview));
    expect(preview.dx, greaterThan(title.dx));

    final tileRect = tester.getRect(find.byType(RideListTile));
    final mapRect = tester.getRect(find.byType(RideRouteMiniMap));
    expect(mapRect.right, closeTo(tileRect.right - 16, 1.5));
    expect(mapRect.top, closeTo(tileRect.top + 6, 1.5));
    expect(mapRect.bottom, closeTo(tileRect.bottom - 6, 1.5));
    expect(RideListTile.sideWidthFraction, 1 / 3);
    expect(
      mapRect.width,
      closeTo((tileRect.width - 32) * RideListTile.sideWidthFraction, 1.5),
    );

    await tester.tap(find.text('Canal ride'));
    expect(viewed, isTrue);
    expect(selected, isFalse);

    await tester.tap(find.byType(Checkbox));
    expect(selected, isTrue);
  });

  testWidgets('themed story tiles use a stats-style card', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: RideListTile(
            item: ActivityListItem(
              ride: const MapRideInfo(id: 'ride-1', name: 'Canal ride'),
            ),
            onView: () {},
            cardColor: AppTheme.cardLight,
            textColor: Colors.black87,
            textSecondaryColor: Colors.black54,
          ),
        ),
      ),
    );

    final card = tester.widget<Card>(find.byType(Card));
    expect(card.color, AppTheme.cardLight);
    expect(card.elevation, 0);
  });

  testWidgets('map and portrait media share the right half of the card', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListView(
            children: [
              RideListTile(
                item: ActivityListItem(
                  ride: const MapRideInfo(
                    id: 'ride-1',
                    name: 'Canal ride along the river toward the coast',
                  ),
                  preview: const [
                    [4.0, 51.0],
                    [4.1, 51.1],
                  ],
                  mediaKind: 'video',
                ),
                onView: () {},
              ),
            ],
          ),
        ),
      ),
    );

    final tileRect = tester.getRect(find.byType(RideListTile));
    final cardWidth = tileRect.width - 32;
    final strip = cardWidth * RideListTile.bothWidthFraction;
    final mediaRect = tester.getRect(find.byKey(RideListTile.mediaKey));
    final mapRect = tester.getRect(find.byType(RideRouteMiniMap));

    expect(RideListTile.bothWidthFraction, 1 / 2);
    expect(RideListTile.mediaAspect, 3 / 4);
    expect(
      mediaRect.width,
      closeTo(mediaRect.height * RideListTile.mediaAspect, 1.5),
    );
    expect(mediaRect.right, closeTo(tileRect.right - 16, 1.5));
    expect(mediaRect.top, closeTo(tileRect.top + 6, 1.5));
    expect(mediaRect.bottom, closeTo(tileRect.bottom - 6, 1.5));
    expect(mapRect.width, greaterThan(mediaRect.width));
    expect(mapRect.left, closeTo(mediaRect.right - strip, 1.5));
    expect(
      mapRect.right,
      closeTo(
        mediaRect.left + mediaRect.width * RidePreviewFade.opaqueStop,
        1.5,
      ),
    );
    expect(find.byIcon(Icons.play_arrow_rounded), findsNothing);
    expect(find.text('Canal ride along the…'), findsOneWidget);
    expect(
      find.text('Canal ride along the river toward the coast'),
      findsNothing,
    );
  });

  testWidgets('title and travel label cross the map; stats stay beside it', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListView(
            children: [
              RideListTile(
                item: ActivityListItem(
                  ride: const MapRideInfo(
                    id: 'ride-1',
                    name: 'Canal ride along the river toward the coast',
                    storyId: 'story-1',
                    storyTitle: 'North Sea coast and the high Alps',
                    distanceM: 32000,
                  ),
                  preview: const [
                    [4.0, 51.0],
                    [4.1, 51.1],
                  ],
                  mediaKind: 'video',
                ),
                onView: () {},
              ),
            ],
          ),
        ),
      ),
    );

    final mapRect = tester.getRect(find.byType(RideRouteMiniMap));
    final title = tester.getRect(find.text('Canal ride along the…'));
    final label = tester.getRect(
      find.text('North Sea coast and the high Alps'),
    );
    final distance = tester.getRect(find.text('32 km'));

    expect(title.left, lessThan(mapRect.left));
    expect(label.right, greaterThan(mapRect.left));
    expect(distance.right, lessThan(mapRect.left));
  });
}
