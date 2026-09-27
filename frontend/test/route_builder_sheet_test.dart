import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:cycle_travels/features/rides/ride_stat_metric_card.dart';
import 'package:cycle_travels/features/routes/route_builder_controller.dart';
import 'package:cycle_travels/features/routes/route_builder_settings.dart';
import 'package:cycle_travels/features/routes/route_builder_sheet.dart';
import 'package:cycle_travels/features/routes/elevation_profile_chart.dart';
import 'package:cycle_travels/features/routes/route_along.dart';
import 'package:cycle_travels/shared/services/route_builder_api_service.dart';
import 'package:cycle_travels/shared/widgets/detail_screen_style.dart';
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
          elevationProfile: [
            for (var i = 0; i < points.length; i++)
              ElevationSample(distanceM: i * 1000, elevationM: 10 + i * 15),
          ],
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
    RouteBuilderController controller, {
    ValueNotifier<RouteCursor?>? cursor,
    ValueChanged<double>? onCursor,
  }) {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    return tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: RouteBuilderSheet(
            controller: controller,
            cursor: cursor,
            onCursor: onCursor,
          ),
        ),
      ),
    );
  }

  Size sheetSize(WidgetTester tester) {
    return tester.getSize(
      find.byKey(const ValueKey('route-builder-sheet-panel')),
    );
  }

  testWidgets('has no tabs and lists waypoints under surface', (tester) async {
    final controller = controllerWithPoints();
    addTearDown(controller.dispose);
    controller.addTap(lat: 51.05, lng: 4.1);
    controller.addTap(lat: 51.2, lng: 4.3);
    await tester.pump(const Duration(milliseconds: 1));

    await pumpSheet(tester, controller);
    await tester.pumpAndSettle();
    await tester.drag(
      find.byKey(const ValueKey('route-builder-sheet-handle')),
      const Offset(0, -500),
    );
    await tester.pumpAndSettle();

    expect(find.text('Overview'), findsNothing);
    expect(find.text('Settings'), findsNothing);
    expect(find.byType(TabBar), findsNothing);
    expect(find.byType(TabBarView), findsNothing);
    expect(find.text('Elevation profile'), findsOneWidget);
    expect(find.text('Surface'), findsOneWidget);
    expect(find.text('Waypoints'), findsOneWidget);

    final surface = tester.getTopLeft(find.text('Surface'));
    final waypoints = tester.getTopLeft(find.text('Waypoints'));
    expect(waypoints.dy, greaterThan(surface.dy));

    expect(find.text('Start'), findsNothing);
    expect(find.text('Via 1'), findsNothing);
    expect(find.text('Place 51.00'), findsOneWidget);
    expect(find.text('Place 51.05'), findsOneWidget);
    expect(find.text('Place 51.10'), findsOneWidget);
    expect(find.text('Place 51.20'), findsOneWidget);
    expect(find.byIcon(Icons.flag_rounded), findsNWidgets(2));
    expect(find.byIcon(Icons.sports_score_rounded), findsNWidgets(2));
    expect(find.byTooltip('Remove waypoint'), findsNWidgets(4));
    expect(find.byTooltip('Reorder waypoint'), findsNWidgets(4));
    expect(
      tester.getSize(find.byType(ReorderableDragStartListener).first).height,
      30,
    );

    await tester.ensureVisible(find.byTooltip('Remove waypoint').at(1));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Remove waypoint').at(1));
    await tester.pump(const Duration(milliseconds: 1));
    expect(controller.waypoints.length, 3);
    expect(find.text('Place 51.05'), findsNothing);
  });

  testWidgets('reorder callback swaps first and last waypoints', (
    tester,
  ) async {
    final controller = controllerWithPoints();
    addTearDown(controller.dispose);

    await pumpSheet(tester, controller);
    await tester.pumpAndSettle();
    await tester.drag(
      find.byKey(const ValueKey('route-builder-sheet-handle')),
      const Offset(0, -500),
    );
    await tester.pumpAndSettle();

    final list = tester.widget<ReorderableListView>(
      find.byType(ReorderableListView),
    );
    list.onReorder(0, 2);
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
    expect(find.byType(PulsePlaceholder), findsNothing);

    controller.addTap(lat: 51.0, lng: 4.0);
    await tester.pump();
    expect(find.byType(PulsePlaceholder), findsNothing);

    controller.addTap(lat: 51.1, lng: 4.2);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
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

  testWidgets(
    'overview uses three ride-style stat cards and an elevation card',
    (tester) async {
      final controller = controllerWithPoints();
      addTearDown(controller.dispose);
      await tester.pump(const Duration(milliseconds: 1));

      await pumpSheet(tester, controller);
      await tester.pumpAndSettle();

      expect(find.byType(TrackStatsGrid), findsOneWidget);
      expect(find.byType(RideStatMetricCard), findsNWidgets(3));
      expect(find.text('3.2 km'), findsOneWidget);
      expect(find.text('15m'), findsOneWidget);
      expect(find.text('40 m'), findsOneWidget);
      expect(find.text('Est. time'), findsOneWidget);
      expect(find.text('Elevation'), findsOneWidget);
      expect(find.text('Distance'), findsOneWidget);
      expect(find.text('Gain'), findsNothing);
      expect(find.text('Loss'), findsNothing);

      final distance = tester.getCenter(find.text('3.2 km'));
      final elevation = tester.getCenter(find.text('40 m'));
      final time = tester.getCenter(find.text('15m'));
      expect(elevation.dy, closeTo(distance.dy, 2));
      expect(time.dy, closeTo(distance.dy, 2));
      expect(elevation.dx, greaterThan(distance.dx));
      expect(time.dx, greaterThan(elevation.dx));

      final distanceIcon = tester.getCenter(find.byIcon(Icons.straighten));
      final distanceLabel = tester.getCenter(find.text('Distance'));
      expect(distanceIcon.dy, lessThan(distanceLabel.dy));
      expect(distanceIcon.dx, closeTo(distanceLabel.dx, 12));

      expect(find.text('Elevation profile'), findsOneWidget);
      expect(find.byType(DetailSectionCard), findsWidgets);
      expect(find.byIcon(Icons.flag_rounded), findsWidgets);
      expect(find.byIcon(Icons.sports_score_rounded), findsWidgets);
      expect(find.text('1'), findsNothing);
      expect(find.text('2'), findsNothing);
      final chart = tester.getRect(find.byType(ElevationProfileChart));
      expect(chart.bottom, lessThanOrEqualTo(900));
      expect(chart.height, greaterThan(100));
      expect(find.byType(TabBarView), findsNothing);
      expect(find.byType(TabBar), findsNothing);

      final panel = tester.widget<Material>(
        find.byKey(const ValueKey('route-builder-sheet-panel')),
      );
      expect(
        panel.color,
        Theme.of(
          tester.element(
            find.byKey(const ValueKey('route-builder-sheet-panel')),
          ),
        ).scaffoldBackgroundColor,
      );
    },
  );

  testWidgets('starts hidden and opens to stats plus elevation after a route', (
    tester,
  ) async {
    final controller = RouteBuilderController(
      debounce: Duration.zero,
      preview: ({required points, surface, directness, elevation}) async {
        return RoutePreview(
          coordinates: points,
          distanceM: 3200,
          elevationM: 40,
          durationS: 900,
        );
      },
      geocode: ({required lat, required lng}) async {
        return 'Place';
      },
    );
    addTearDown(controller.dispose);

    await pumpSheet(tester, controller);
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('route-builder-sheet-panel')),
      findsNothing,
    );

    controller.addTap(lat: 51.0, lng: 4.0);
    await tester.pump();
    expect(
      find.byKey(const ValueKey('route-builder-sheet-panel')),
      findsNothing,
    );

    controller.addTap(lat: 51.1, lng: 4.2);
    await tester.pump();
    await tester.pumpAndSettle();
    const media = MediaQueryData(size: Size(400, 900));
    final peekH = RouteBuilderSheet.peekFractionFor(media) * 900;
    expect(sheetSize(tester).height, closeTo(peekH, 8));
    expect(find.byType(TrackStatsGrid), findsOneWidget);
    expect(find.text('Elevation profile'), findsOneWidget);
  });

  testWidgets('collapsed drawer after a route still shows the three stats', (
    tester,
  ) async {
    final controller = controllerWithPoints();
    addTearDown(controller.dispose);
    await tester.pump(const Duration(milliseconds: 1));
    await pumpSheet(tester, controller);
    await tester.pumpAndSettle();

    const media = MediaQueryData(size: Size(400, 900));
    final minH = RouteBuilderSheet.minFractionFor(media) * 900;
    await tester.drag(
      find.byKey(const ValueKey('route-builder-sheet-handle')),
      const Offset(0, 400),
    );
    await tester.pumpAndSettle();

    expect(sheetSize(tester).height, closeTo(minH, 8));
    expect(find.byType(TrackStatsGrid), findsOneWidget);
    expect(find.byType(RideStatMetricCard), findsNWidgets(3));
    final stats = tester.getRect(find.byType(TrackStatsGrid));
    final panel = tester.getRect(
      find.byKey(const ValueKey('route-builder-sheet-panel')),
    );
    expect(stats.top, greaterThanOrEqualTo(panel.top));
    expect(stats.bottom, lessThanOrEqualTo(panel.bottom + 1));
    expect(panel.bottom - stats.bottom, greaterThanOrEqualTo(8));
  });

  testWidgets('min drawer keeps stats above the home indicator', (
    tester,
  ) async {
    tester.view.padding = const FakeViewPadding(bottom: 34);
    tester.view.viewPadding = const FakeViewPadding(bottom: 34);
    addTearDown(tester.view.resetPadding);
    addTearDown(tester.view.resetViewPadding);

    final controller = controllerWithPoints();
    addTearDown(controller.dispose);
    await tester.pump(const Duration(milliseconds: 1));
    await pumpSheet(tester, controller);
    await tester.pumpAndSettle();
    await tester.drag(
      find.byKey(const ValueKey('route-builder-sheet-handle')),
      const Offset(0, 500),
    );
    await tester.pumpAndSettle();

    final stats = tester.getRect(find.byType(TrackStatsGrid));
    final panel = tester.getRect(
      find.byKey(const ValueKey('route-builder-sheet-panel')),
    );
    expect(stats.bottom, lessThanOrEqualTo(panel.bottom - 34 + 1));
    expect(find.byType(RideStatMetricCard), findsNWidgets(3));
  });

  testWidgets('elevation drag reports a cursor distance', (tester) async {
    final distances = <double>[];
    final cursor = ValueNotifier<RouteCursor?>(null);
    addTearDown(cursor.dispose);
    final controller = controllerWithPoints();
    addTearDown(controller.dispose);
    await tester.pump(const Duration(milliseconds: 1));
    await pumpSheet(
      tester,
      controller,
      cursor: cursor,
      onCursor: (value) {
        distances.add(value);
        cursor.value = RouteCursor(
          distanceM: value,
          lng: 4.0,
          lat: 51.0,
          elevationM: 20,
        );
      },
    );
    await tester.pumpAndSettle();
    await tester.drag(
      find.byKey(const ValueKey('route-builder-sheet-handle')),
      const Offset(0, -500),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('elevation-profile-plot')));
    await tester.pump();
    expect(distances, isNotEmpty);
    expect(find.textContaining(' · '), findsWidgets);
  });

  testWidgets('sheet handle drags the drawer taller', (tester) async {
    final controller = controllerWithPoints();
    addTearDown(controller.dispose);
    await tester.pump(const Duration(milliseconds: 1));
    await pumpSheet(tester, controller);
    await tester.pumpAndSettle();

    final before = sheetSize(tester).height;
    await tester.drag(
      find.byKey(const ValueKey('route-builder-sheet-handle')),
      const Offset(0, -280),
    );
    await tester.pumpAndSettle();
    expect(sheetSize(tester).height, greaterThan(before + 40));
  });

  test('sheet min shows full stats, peek adds profile, max is 70%', () {
    const media = MediaQueryData(size: Size(400, 900));
    const inset = MediaQueryData(
      size: Size(400, 900),
      viewPadding: EdgeInsets.only(bottom: 34),
      padding: EdgeInsets.only(bottom: 34),
    );
    final min = RouteBuilderSheet.minFractionFor(media);
    final peek = RouteBuilderSheet.peekFractionFor(media);
    final insetMin = RouteBuilderSheet.minFractionFor(inset);
    expect(min, lessThan(peek));
    expect(insetMin, greaterThan(min));
    expect(RouteBuilderSheet.maxFraction, 0.70);
    expect(peek, lessThan(0.70));
    expect(min * 900, greaterThan(120));
    expect(peek * 900, greaterThan(300));
    expect(RouteBuilderSheet.fitBottomInsetFor(media), greaterThan(peek * 900));
  });

  testWidgets('settings sheet exposes routing preferences', (tester) async {
    final controller = RouteBuilderController(
      debounce: Duration.zero,
      preview: ({required points, surface, directness, elevation}) async {
        return const RoutePreview(coordinates: [], distanceM: 0, elevationM: 0);
      },
    );
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: RouteBuilderSettingsSheet(controller: controller)),
      ),
    );

    expect(find.text('Route settings'), findsOneWidget);
    expect(find.text('Any'), findsNWidgets(3));
    expect(find.text('Clear'), findsNothing);
    expect(
      find.byKey(const ValueKey('route-builder-surface-slider')),
      findsNothing,
    );

    await tester.tap(find.byKey(const ValueKey('route-builder-surface-any')));
    await tester.pump();
    expect(controller.surface, 0.5);
    expect(
      find.byKey(const ValueKey('route-builder-surface-slider')),
      findsOneWidget,
    );
  });
}
