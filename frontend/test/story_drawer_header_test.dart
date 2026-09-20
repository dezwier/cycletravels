import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:cycle_travels/features/stories/story_drawer_header.dart';

void main() {
  testWidgets('shows story title, date and author, with owner action badge',
      (tester) async {
    var dismissed = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StoryDrawerHeader(
            title: 'Alps By Bike',
            timeUpdated: '2026-09-20T10:00:00',
            authorName: 'Desire',
            showOwnerActions: true,
            isDeleting: false,
            onEdit: () {},
            onDelete: () {},
            onDismiss: () => dismissed = true,
          ),
        ),
      ),
    );

    expect(find.text('Story'), findsNothing);
    expect(find.text('Alps By Bike'), findsOneWidget);
    expect(find.text('Sep 20, 2026 • Desire'), findsOneWidget);
    expect(find.byTooltip('Edit story'), findsOneWidget);
    expect(find.byTooltip('Delete story'), findsOneWidget);

    await tester.tap(find.byTooltip('Close'));
    expect(dismissed, isTrue);
  });

  testWidgets('hides edit and delete when not the author', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StoryDrawerHeader(
            title: 'Alps By Bike',
            authorName: 'Desire',
            showOwnerActions: false,
            isDeleting: false,
            onEdit: () {},
            onDelete: () {},
            onDismiss: () {},
          ),
        ),
      ),
    );

    expect(find.byTooltip('Edit story'), findsNothing);
    expect(find.byTooltip('Delete story'), findsNothing);
    expect(find.byTooltip('Close'), findsOneWidget);
  });
}
