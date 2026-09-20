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

  testWidgets('view sits under the checkbox and route sketch is on the right',
      (tester) async {
    var viewed = false;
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
            onToggleSelect: () {},
          ),
        ),
      ),
    );

    expect(find.text('View'), findsNothing);
    expect(find.byTooltip('View'), findsOneWidget);
    expect(find.byType(Checkbox), findsOneWidget);
    expect(find.byType(RideRoutePreview), findsOneWidget);

    final checkbox = tester.getCenter(find.byType(Checkbox));
    final view = tester.getCenter(find.byTooltip('View'));
    final preview = tester.getCenter(find.byType(RideRoutePreview));
    expect(view.dy, greaterThan(checkbox.dy));
    expect((view.dx - checkbox.dx).abs(), lessThan(8));
    expect(preview.dx, greaterThan(view.dx));

    await tester.tap(find.byTooltip('View'));
    expect(viewed, isTrue);
  });
}
