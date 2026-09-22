import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:cycle_travels/features/routes/route_builder_controller.dart';
import 'package:cycle_travels/features/routes/route_builder_sheet.dart';
import 'package:cycle_travels/features/routes/elevation_profile_chart.dart';
import 'package:cycle_travels/shared/services/route_builder_api_service.dart';
import 'package:cycle_travels/shared/widgets/pulse_placeholder.dart';

void main() {
  RouteBuilderController controllerWithPoints() {
    final controller = RouteBuilderController(
      debounce: Duration.zero,
      preview: ({required points, surface, directness, elevation}) async {
        return RoutePreview(
          coordinates: points,
          distanceM: 3200,
          elevationM: 40,
          durationS: 900,
          elevationLossM: 12,
        );
      },
      geocode: ({required lat, required lng}) async {
        return 'Place ${lat.toStringAsFixed(2)}';
      },
    );
    controller.addTap(lat: 51.0, lng: 4.0);
    controller.addTap(lat: 51.1, lng: 4.2);
    return controller;
  }

  Future<void> pumpSheet(
    WidgetTester tester,
    RouteBuilderController controller,
  ) {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    return tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: RouteBuilderSheet(controller: controller),
        ),
      ),
    );
  }

  testWidgets('shows three tabs and settings stay expanded', (tester) async {
    final controller = RouteBuilderController(
      debounce: Duration.zero,
      preview: ({required points, surface, directness, elevation}) async {
        return const RoutePreview(
          coordinates: [],
          distanceM: 0,
          elevationM: 0,
        );
      },
    );
    addTearDown(controller.dispose);
    await pumpSheet(tester, controller);
    await tester.pumpAndSettle();

    expect(find.text('Overview'), findsOneWidget);
    expect(find.text('Waypoints'), findsOneWidget);
    expect(find.text('Settings'), findsOneWidget);
    expect(find.byType(TabBarView), findsNothing);
    expect(find.byTooltip('Minimize'), findsNothing);

    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('Any'), findsNWidgets(3));
    expect(find.text('Clear'), findsNothing);
    expect(find.byKey(const ValueKey('route-builder-surface-slider')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('route-builder-surface-any')));
    await tester.pump();
    expect(controller.surface, 0.5);
    expect(find.byKey(const ValueKey('route-builder-surface-slider')), findsOneWidget);
  });

  testWidgets('lists every waypoint for delete and reorder', (tester) async {
    final controller = controllerWithPoints();
    addTearDown(controller.dispose);
    controller.addTap(lat: 51.05, lng: 4.1);
    controller.addTap(lat: 51.2, lng: 4.3);
    await tester.pump(const Duration(milliseconds: 1));

    await pumpSheet(tester, controller);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Waypoints'));
    await tester.pumpAndSettle();

    expect(find.text('Start'), findsNothing);
    expect(find.text('Via 1'), findsNothing);
    expect(find.text('Place 51.00'), findsOneWidget);
    expect(find.text('Place 51.05'), findsOneWidget);
    expect(find.text('Place 51.10'), findsOneWidget);
    expect(find.text('Place 51.20'), findsOneWidget);
    expect(find.byIcon(Icons.flag_rounded), findsOneWidget);
    expect(find.byIcon(Icons.sports_score_rounded), findsOneWidget);
    expect(find.byTooltip('Remove waypoint'), findsNWidgets(4));
    expect(find.byTooltip('Reorder waypoint'), findsNWidgets(4));
    expect(tester.getSize(find.byType(ReorderableDragStartListener).first).height, 30);

    await tester.tap(find.byTooltip('Remove waypoint').at(1));
    await tester.pump(const Duration(milliseconds: 1));
    expect(controller.waypoints.length, 3);
    expect(find.text('Place 51.05'), findsNothing);
  });

  testWidgets('reorder callback swaps first and last waypoints', (tester) async {
    final controller = controllerWithPoints();
    addTearDown(controller.dispose);

    await pumpSheet(tester, controller);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Waypoints'));
    await tester.pumpAndSettle();

    final list = tester.widget<ReorderableListView>(
      find.byType(ReorderableListView),
    );
    list.onReorder!(0, 2);
    await tester.pump(const Duration(milliseconds: 1));

    expect(controller.waypoints.first.lat, 51.1);
    expect(controller.waypoints.last.lat, 51.0);
  });

  testWidgets('loading overview is a full-width pulse', (tester) async {
    final pending = Completer<RoutePreview>();
    final controller = RouteBuilderController(
      debounce: Duration.zero,
      preview: ({required points, surface, directness, elevation}) {
        return pending.future;
      },
    );
    addTearDown(controller.dispose);

    await pumpSheet(tester, controller);
    await tester.pumpAndSettle();

    controller.addTap(lat: 51.0, lng: 4.0);
    controller.addTap(lat: 51.1, lng: 4.2);
    await tester.pump(const Duration(milliseconds: 1));
    expect(find.byType(PulsePlaceholder), findsWidgets);

    pending.complete(
      const RoutePreview(
        coordinates: [
          [4.0, 51.0],
          [4.2, 51.1],
        ],
        distanceM: 1000,
        elevationM: 10,
      ),
    );
    await tester.pump();
  });

  testWidgets('overview stats sit on one badge row', (tester) async {
    final controller = controllerWithPoints();
    addTearDown(controller.dispose);
    await tester.pump(const Duration(milliseconds: 1));

    await pumpSheet(tester, controller);
    await tester.pumpAndSettle();

    expect(find.text('3.2 km'), findsOneWidget);
    expect(find.text('15m'), findsOneWidget);
    expect(find.text('40 m'), findsOneWidget);
    expect(find.text('12 m'), findsOneWidget);

    final distance = tester.getCenter(find.text('3.2 km'));
    final time = tester.getCenter(find.text('15m'));
    final gain = tester.getCenter(find.text('40 m'));
    final loss = tester.getCenter(find.text('12 m'));
    expect(time.dy, closeTo(distance.dy, 1));
    expect(gain.dy, closeTo(distance.dy, 1));
    expect(loss.dy, closeTo(distance.dy, 1));
    expect(time.dx, greaterThan(distance.dx));
    expect(gain.dx, greaterThan(time.dx));
    expect(loss.dx, greaterThan(gain.dx));

    final distanceIcon = tester.getCenter(find.byIcon(Icons.straighten_rounded));
    final distanceLabel = tester.getCenter(find.text('Distance'));
    expect(distanceIcon.dy, closeTo(distanceLabel.dy, 2));
    expect(distanceIcon.dx, lessThan(distanceLabel.dx));

    final chart = tester.getRect(find.byType(ElevationProfileChart));
    expect(chart.bottom, lessThanOrEqualTo(900));
    expect(find.byType(TabBarView), findsNothing);
  });

  test('sheet min is stats only, default includes profile, max is 90%', () {
    const media = MediaQueryData(size: Size(400, 900));
    final min = RouteBuilderSheet.minFractionFor(media);
    final peek = RouteBuilderSheet.peekFractionFor(media);
    expect(min, lessThan(peek));
    expect(RouteBuilderSheet.maxFraction, 0.90);
    expect(peek, lessThan(0.90));
    expect(min * 900, lessThan(200));
    expect(peek * 900, greaterThan(300));
  });
}
