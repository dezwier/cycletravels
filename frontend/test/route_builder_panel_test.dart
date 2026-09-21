import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:cycle_travels/features/routes/route_builder_controller.dart';
import 'package:cycle_travels/features/routes/route_builder_panel.dart';
import 'package:cycle_travels/shared/services/route_builder_api_service.dart';
import 'package:cycle_travels/shared/widgets/pulse_placeholder.dart';

void main() {
  RouteBuilderController controllerWithPoints() {
    final controller = RouteBuilderController(
      debounce: Duration.zero,
      preview:
          ({
            required points,
            surface,
            directness,
            elevation,
          }) async {
            return RoutePreview(
              coordinates: points,
              distanceM: 3200,
              elevationM: 40,
            );
          },
    );
    controller.addTap(lat: 51.0, lng: 4.0);
    controller.addTap(lat: 51.1, lng: 4.2);
    return controller;
  }

  testWidgets("Don't mind disables sliders until turned off", (tester) async {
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

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Stack(
            children: [
              RouteBuilderPanel(controller: controller, onDone: () {}),
            ],
          ),
        ),
      ),
    );

    Slider surfaceSlider() => tester.widget<Slider>(
      find.byKey(const ValueKey('route-builder-surface-slider')),
    );
    expect(surfaceSlider().onChanged, isNull);

    await tester.tap(find.byKey(const ValueKey('route-builder-surface-dont-mind')));
    await tester.pump();
    expect(controller.surface, 0.5);
    expect(surfaceSlider().onChanged, isNotNull);

    await tester.tap(find.byKey(const ValueKey('route-builder-surface-dont-mind')));
    await tester.pump();
    expect(controller.surface, isNull);
    expect(surfaceSlider().onChanged, isNull);
  });

  testWidgets('reorder callback swaps Start and End labels', (tester) async {
    final controller = controllerWithPoints();
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Stack(
            children: [
              RouteBuilderPanel(controller: controller, onDone: () {}),
            ],
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 1));

    expect(find.text('Start'), findsOneWidget);
    expect(find.text('End'), findsOneWidget);

    final list = tester.widget<ReorderableListView>(
      find.byType(ReorderableListView),
    );
    list.onReorder(0, 2);
    await tester.pump(const Duration(milliseconds: 1));

    expect(controller.waypoints.first.lat, 51.1);
    expect(controller.waypoints.last.lat, 51.0);
  });

  testWidgets('loading stats row is a full-width pulse', (tester) async {
    final pending = Completer<RoutePreview>();
    final controller = RouteBuilderController(
      debounce: Duration.zero,
      preview: ({required points, surface, directness, elevation}) {
        return pending.future;
      },
    );
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Stack(
            children: [
              RouteBuilderPanel(controller: controller, onDone: () {}),
            ],
          ),
        ),
      ),
    );

    controller.addTap(lat: 51.0, lng: 4.0);
    controller.addTap(lat: 51.1, lng: 4.2);
    await tester.pump(const Duration(milliseconds: 1));
    expect(find.byType(PulsePlaceholder), findsOneWidget);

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
}
