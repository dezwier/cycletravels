import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:cycle_travels/features/routes/route_builder_waypoint_delete.dart';

void main() {
  testWidgets('delete control sits above the waypoint anchor', (tester) async {
    var pressed = 0;
    const anchor = Offset(120, 200);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Stack(
            children: [
              RouteBuilderWaypointDelete(
                key: const ValueKey('route-builder-delete-waypoint'),
                anchor: anchor,
                onPressed: () => pressed++,
              ),
            ],
          ),
        ),
      ),
    );

    final button = tester.getRect(
      find.byKey(const ValueKey('route-builder-delete-waypoint')),
    );
    expect(button.left, closeTo(anchor.dx + 8, 0.1));
    expect(button.top, closeTo(anchor.dy - 32, 0.1));

    await tester.tap(find.byType(InkWell));
    expect(pressed, 1);
  });
}
