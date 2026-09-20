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

  test('storyDateRangeLabel matches first and last activity months', () {
    expect(
      storyDateRangeLabel(DateTime(2024, 3, 2), DateTime(2024, 3, 28)),
      'Mar 2024',
    );
    expect(
      storyDateRangeLabel(DateTime(2023, 7, 1), DateTime(2023, 8, 20)),
      'Jul - Aug 2023',
    );
    expect(
      storyDateRangeLabel(DateTime(2023, 11, 1), DateTime(2024, 2, 10)),
      'Nov 2023 - Feb 2024',
    );
  });

  test('storyOverviewSubtitle joins km and date range', () {
    expect(
      storyOverviewSubtitle(
        distanceM: 248400,
        firstActivityAt: DateTime(2023, 7, 2),
        lastActivityAt: DateTime(2023, 8, 19),
      ),
      '248 km · Jul - Aug 2023',
    );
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
                  'distance_m': 248400,
                  'first_activity_at': '2023-07-02T08:00:00Z',
                  'last_activity_at': '2023-08-19T08:00:00Z',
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
    expect(find.text('248 km · Jul - Aug 2023'), findsOneWidget);
    expect(find.text('desire'), findsNothing);
    expect(find.byType(RideRoutePreview), findsOneWidget);

    final title = tester.getCenter(find.text('Alps By Bike'));
    final contour = tester.getCenter(find.byType(RideRoutePreview));
    expect(contour.dx, greaterThan(title.dx));

    final cardRect = tester.getRect(find.byType(StoryOverviewCard));
    final contourSize = tester.getSize(find.byType(RideRoutePreview));
    expect(contourSize.width, greaterThan(cardRect.width / 3 + 20));
    expect(contour.dx, greaterThan(cardRect.left + cardRect.width * 0.55));
  });
}
