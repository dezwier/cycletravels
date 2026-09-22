import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:cycle_travels/features/map/map_control_buttons.dart';

void main() {
  testWidgets('filter FAB sits below the location button', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Stack(
            children: [
              MapControlButtons(
                onCenterLocation: () {},
                onFilter: () {},
              ),
            ],
          ),
        ),
      ),
    );

    final location = tester.getCenter(find.byTooltip('Center on my location'));
    final filter = tester.getCenter(find.byTooltip('Filter rides'));
    expect(filter.dy, greaterThan(location.dy));
  });

  testWidgets('center FAB can show an eye to fit a route', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Stack(
            children: [
              MapControlButtons(
                onCenterLocation: () {},
                centerIcon: Icons.visibility_rounded,
                centerTooltip: 'Center route',
              ),
            ],
          ),
        ),
      ),
    );

    expect(find.byTooltip('Center on my location'), findsNothing);
    expect(find.byTooltip('Center route'), findsOneWidget);
    expect(find.byIcon(Icons.visibility_rounded), findsOneWidget);
    expect(find.byIcon(Icons.my_location), findsNothing);
  });
}
