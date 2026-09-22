import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:cycle_travels/features/stories/story_hero_layout.dart';
import 'package:cycle_travels/shared/widgets/detail_hero_header.dart';

void main() {
  testWidgets('banner shows title and subtitle on the image', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: StoryBannerImage(
            height: 180,
            title: 'Alps By Bike',
            subtitle: '248 km · Jul - Aug 2023',
          ),
        ),
      ),
    );

    expect(find.text('Alps By Bike'), findsOneWidget);
    expect(find.text('248 km · Jul - Aug 2023'), findsOneWidget);
    expect(find.text('Story'), findsNothing);
    expect(find.byTooltip('Close'), findsNothing);
    expect(find.byTooltip('Edit travel'), findsNothing);
  });

  testWidgets('long press reveals owner edit and delete on the image', (
    tester,
  ) async {
    var edited = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StoryBannerImage(
            height: 180,
            title: 'Alps By Bike',
            showOwnerActions: true,
            onEdit: () => edited = true,
            onDelete: () {},
          ),
        ),
      ),
    );

    expect(find.byTooltip('Edit travel'), findsOneWidget);
    expect(
      tester.widget<AnimatedOpacity>(find.byType(AnimatedOpacity)).opacity,
      0,
    );

    await tester.longPress(find.text('Alps By Bike'));
    await tester.pumpAndSettle();

    expect(
      tester.widget<AnimatedOpacity>(find.byType(AnimatedOpacity)).opacity,
      1,
    );
    await tester.tap(find.byTooltip('Edit travel'));
    expect(edited, isTrue);
  });

  testWidgets('long press does nothing when not the author', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: StoryBannerImage(
            height: 180,
            title: 'Alps By Bike',
            showOwnerActions: false,
          ),
        ),
      ),
    );

    await tester.longPress(find.text('Alps By Bike'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Edit travel'), findsNothing);
    expect(find.byTooltip('Delete travel'), findsNothing);
  });

  testWidgets('without an image shows title and time, not a banner', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: DetailHeroHeader(
            title: 'Morning loop',
            subtitle: '19 Sep 2026 · 07:30',
          ),
        ),
      ),
    );

    expect(find.text('Morning loop'), findsOneWidget);
    expect(find.text('19 Sep 2026 · 07:30'), findsOneWidget);
    expect(find.byType(StoryBannerImage), findsNothing);
  });

  testWidgets('with an image uses the collection banner overlay', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: DetailHeroHeader(
            title: 'Alps By Bike',
            subtitle: 'Jul 2023',
            imageUrl: 'https://example.com/cover.jpg',
          ),
        ),
      ),
    );

    expect(find.byType(StoryBannerImage), findsOneWidget);
    expect(find.text('Alps By Bike'), findsOneWidget);
    expect(find.text('Jul 2023'), findsOneWidget);
  });
}
