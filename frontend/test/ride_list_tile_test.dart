import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:cycle_travels/features/map/map_ride_info.dart';
import 'package:cycle_travels/features/rides/ride_list_tile.dart';
import 'package:cycle_travels/features/rides/ride_route_preview.dart';

void main() {
  test('parses preview coordinates and story color', () {
    final item = ActivityListItem.fromJson({
      'id': 'ride-1',
      'name': 'Canal ride',
      'route_color': '#E53935',
      'preview': [
        [4.0, 51.0],
        [4.1, 51.1],
      ],
    });
    expect(item.routeColor, '#E53935');
    expect(item.preview, [
      [4.0, 51.0],
      [4.1, 51.1],
    ]);
  });

  testWidgets('tapping the card views the ride; checkbox still selects',
      (tester) async {
    var viewed = false;
    var selected = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: RideListTile(
            item: ActivityListItem(
              ride: const MapRideInfo(id: 'ride-1', name: 'Canal ride'),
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

    await tester.tap(find.text('Canal ride'));
    expect(viewed, isTrue);
    expect(selected, isFalse);

    await tester.tap(find.byType(Checkbox));
    expect(selected, isTrue);
  });
}
