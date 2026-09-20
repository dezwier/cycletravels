import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:cycle_travels/features/rides/ride_route_preview.dart';
import 'package:cycle_travels/features/stories/story_overview_card.dart';

void main() {
  test('storyPreviewFromJson keeps each ride as its own polyline', () {
    final preview = storyPreviewFromJson([
      [
        [4, 51],
        [4.1, 51.1],
      ],
      [
        [5.0, 50.0],
        [5.2, 50.2],
      ],
    ]);
    expect(preview.length, 2);
    expect(preview.first.first, [4.0, 51.0]);
    expect(preview.last.first, [5.0, 50.0]);
  });

  test('reorderItems matches ReorderableListView index adjustment', () {
    expect(reorderItems(['a', 'b', 'c'], 0, 2), ['b', 'a', 'c']);
    expect(reorderItems(['a', 'b', 'c'], 2, 0), ['c', 'a', 'b']);
  });

  testWidgets('overview card shows title and contour, not the author', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 400,
              child: StoryOverviewCard(
                story: {
                  'id': 'story-1',
                  'title': 'Alps By Bike',
                  'author': {'name': 'desire'},
                  'route_color': '#E53935',
                  'preview': [
                    [
                      [4.0, 51.0],
                      [4.1, 51.1],
                    ],
                    [
                      [5.0, 50.0],
                      [5.2, 50.2],
                    ],
                  ],
                },
              ),
            ),
          ),
        ),
      ),
    );

    expect(find.text('Alps By Bike'), findsOneWidget);
    expect(find.text('desire'), findsNothing);
    expect(find.byType(RideRoutePreview), findsOneWidget);

    final title = tester.getCenter(find.text('Alps By Bike'));
    final contour = tester.getCenter(find.byType(RideRoutePreview));
    expect(contour.dx, greaterThan(title.dx));
  });
}
