import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:cycle_travels/features/rides/ride_title_line.dart';

void main() {
  testWidgets('shows collection after a dot and tapping it is independent',
      (tester) async {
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

    expect(find.textContaining('Canal ride'), findsOneWidget);
    expect(find.text('Alps By Bike'), findsOneWidget);
    expect(find.textContaining('·'), findsOneWidget);

    await tester.tap(find.text('Alps By Bike'));
    expect(storyTapped, isTrue);
    expect(parentTapped, isFalse);
  });
}
