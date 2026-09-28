import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:cycle_travels/features/rides/ride_title_line.dart';

void main() {
  test('clips a title only past the character limit', () {
    expect(RideTitleLine.clip('Canal ride', 20), 'Canal ride');
    expect(
      RideTitleLine.clip('Canal ride along the river toward the coast', 20),
      'Canal ride along the…',
    );
  });

  testWidgets('shows collection in a badge and tapping it is independent', (
    tester,
  ) async {
    var storyTapped = false;
    var parentTapped = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: InkWell(
            onTap: () => parentTapped = true,
            child: RideTitleLine(
              title: 'Canal ride',
              storyTitle: 'Alps By Bike',
              onStoryTap: () => storyTapped = true,
              titleStyle: const TextStyle(fontSize: 16, color: Colors.black),
            ),
          ),
        ),
      ),
    );

    expect(find.text('Canal ride'), findsOneWidget);
    expect(find.text('Alps By Bike'), findsOneWidget);
    expect(find.textContaining('·'), findsNothing);

    await tester.tap(find.text('Alps By Bike'));
    expect(storyTapped, isTrue);
    expect(parentTapped, isFalse);
  });

  testWidgets('shows a subtle index before the ride title', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: RideTitleLine(
            index: 1,
            title: 'Morning ride',
            titleStyle: const TextStyle(fontSize: 16, color: Colors.black),
          ),
        ),
      ),
    );

    expect(find.text('1.'), findsOneWidget);
    expect(find.text('Morning ride'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('1.')).dx,
      lessThan(tester.getTopLeft(find.text('Morning ride')).dx),
    );
  });

  testWidgets('can place the travel badge under the title', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: RideTitleLine(
            badgeBelow: true,
            title: 'Canal ride',
            storyTitle: 'Alps By Bike',
            titleStyle: TextStyle(fontSize: 16, color: Colors.black),
          ),
        ),
      ),
    );

    final title = tester.getRect(find.text('Canal ride'));
    final badge = tester.getRect(find.text('Alps By Bike'));
    expect(badge.top, greaterThan(title.bottom - 1));
    expect(badge.left, greaterThanOrEqualTo(title.left));
    expect(badge.left, lessThan(title.left + 12));
  });
}
