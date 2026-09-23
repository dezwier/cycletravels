import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:cycle_travels/features/routes/route_builder_controller.dart';
import 'package:cycle_travels/features/routes/waypoint_insert.dart';
import 'package:cycle_travels/shared/services/route_builder_api_service.dart';

void main() {
  test('second tap appends and later mid-line tap inserts', () async {
    final calls = <List<List<double>>>[];
    final controller = RouteBuilderController(
      debounce: Duration.zero,
      preview: ({required points, surface, directness, elevation}) async {
        calls.add(points);
        return RoutePreview(
          coordinates: points,
          distanceM: 1,
          elevationM: 0,
        );
      },
    );
    addTearDown(controller.dispose);

    controller.addTap(lat: 51.0, lng: 4.0);
    controller.addTap(lat: 51.0, lng: 4.2);
    await Future<void>.delayed(Duration.zero);
    expect(controller.waypoints.length, 2);

    controller.addTap(lat: 51.0, lng: 4.1);
    expect(controller.waypoints[1].lng, 4.1);
    expect(controller.waypoints.last.lng, 4.2);
    await Future<void>.delayed(Duration.zero);
    expect(calls.last[1][0], 4.1);
  });

  test('clear resets geometry', () {
    final controller = RouteBuilderController(
      debounce: Duration.zero,
      preview: ({required points, surface, directness, elevation}) async {
        return const RoutePreview(
          coordinates: [
            [4.0, 51.0],
            [4.2, 51.0],
          ],
          distanceM: 10,
          elevationM: 1,
        );
      },
    );
    addTearDown(controller.dispose);
    controller.addTap(lat: 51.0, lng: 4.0);
    controller.clear();
    expect(controller.waypoints, isEmpty);
    expect(controller.coordinates, isEmpty);
  });

  test('caps at max waypoints', () {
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
    for (var i = 0; i < maxRouteWaypoints; i++) {
      controller.addTap(lat: 51.0, lng: 4.0 + i * 0.01);
    }
    controller.addTap(lat: 52.0, lng: 5.0);
    expect(controller.waypoints.length, maxRouteWaypoints);
    expect(controller.error, contains('20'));
  });

  test('replaceAt moves a waypoint without changing count', () async {
    final controller = RouteBuilderController(
      debounce: Duration.zero,
      preview: ({required points, surface, directness, elevation}) async {
        return RoutePreview(
          coordinates: points,
          distanceM: 1,
          elevationM: 0,
        );
      },
    );
    addTearDown(controller.dispose);

    controller.addTap(lat: 51.0, lng: 4.0);
    controller.addTap(lat: 51.0, lng: 4.2);
    await Future<void>.delayed(Duration.zero);
    controller.replaceAt(0, lat: 50.5, lng: 3.9);
    expect(controller.waypoints.length, 2);
    expect(controller.waypoints.first.lat, 50.5);
    expect(controller.waypoints.first.lng, 3.9);
    expect(controller.waypoints.last.lng, 4.2);
    await Future<void>.delayed(Duration.zero);
    expect(controller.coordinates.first[1], 50.5);
  });

  test('undo restores waypoints across add replace and delete', () async {
    final controller = RouteBuilderController(
      debounce: Duration.zero,
      preview: ({required points, surface, directness, elevation}) async {
        return RoutePreview(
          coordinates: points,
          distanceM: 1,
          elevationM: 0,
        );
      },
    );
    addTearDown(controller.dispose);

    controller.addTap(lat: 51.0, lng: 4.0);
    controller.addTap(lat: 51.0, lng: 4.2);
    await Future<void>.delayed(Duration.zero);
    controller.replaceAt(1, lat: 51.2, lng: 4.4);
    controller.removeAt(0);
    expect(controller.waypoints, hasLength(1));
    expect(controller.waypoints.first.lat, 51.2);

    controller.undo();
    expect(controller.waypoints, hasLength(2));
    expect(controller.waypoints.first.lat, 51.0);
    expect(controller.waypoints.last.lat, 51.2);

    controller.undo();
    expect(controller.waypoints.last.lat, 51.0);
    expect(controller.waypoints.last.lng, 4.2);

    controller.undo();
    expect(controller.waypoints, hasLength(1));
    controller.undo();
    expect(controller.waypoints, isEmpty);
    expect(controller.canUndo, isFalse);
  });

  test('first preview loads once; extra waypoints keep previous stats', () async {
    var calls = 0;
    final pending = <Completer<RoutePreview>>[];
    final controller = RouteBuilderController(
      debounce: Duration.zero,
      preview: ({required points, surface, directness, elevation}) {
        calls += 1;
        final completer = Completer<RoutePreview>();
        pending.add(completer);
        return completer.future;
      },
    );
    addTearDown(controller.dispose);

    controller.addTap(lat: 51.0, lng: 4.0);
    expect(controller.loading, isFalse);
    expect(calls, 0);

    controller.addTap(lat: 51.0, lng: 4.2);
    expect(controller.loading, isTrue);
    expect(calls, 0);
    await Future<void>.delayed(Duration.zero);
    expect(calls, 1);
    expect(controller.loading, isTrue);

    pending.first.complete(
      RoutePreview(
        coordinates: const [
          [4.0, 51.0],
          [4.2, 51.0],
        ],
        distanceM: 10,
        elevationM: 1,
        durationS: 60,
      ),
    );
    await Future<void>.delayed(Duration.zero);
    expect(controller.loading, isFalse);
    expect(controller.distanceM, 10);

    controller.addTap(lat: 51.0, lng: 4.1);
    expect(controller.loading, isFalse);
    expect(controller.distanceM, 10);
    await Future<void>.delayed(Duration.zero);
    expect(calls, 2);
    expect(controller.loading, isFalse);
    pending.last.complete(
      RoutePreview(
        coordinates: const [
          [4.0, 51.0],
          [4.1, 51.0],
          [4.2, 51.0],
        ],
        distanceM: 20,
        elevationM: 2,
        durationS: 90,
      ),
    );
    await Future<void>.delayed(Duration.zero);
    expect(controller.distanceM, 20);
    expect(controller.loading, isFalse);
  });

  test('fills waypoint addresses from reverse geocode', () async {
    final controller = RouteBuilderController(
      debounce: Duration.zero,
      preview: ({required points, surface, directness, elevation}) async {
        return RoutePreview(
          coordinates: points,
          distanceM: 1,
          elevationM: 0,
        );
      },
      geocode: ({required lat, required lng}) async => 'Canal street',
    );
    addTearDown(controller.dispose);

    controller.addTap(lat: 51.0, lng: 4.0);
    await Future<void>.delayed(Duration.zero);
    expect(controller.waypoints.first.address, 'Canal street');
  });

  test('edit seed keeps the saved line until a waypoint changes', () async {
    var previews = 0;
    final controller = RouteBuilderController(
      debounce: Duration.zero,
      geocode: ({required lat, required lng}) async => 'Canal street',
      preview: ({required points, surface, directness, elevation}) async {
        previews++;
        return RoutePreview(
          coordinates: const [
            [0.0, 0.0],
            [0.0001, 0.0],
          ],
          distanceM: 10,
          elevationM: 0,
        );
      },
    );
    addTearDown(controller.dispose);

    controller.loadSeed(
      TrackBuilderSeed(
        waypoints: const [
          RouteWaypoint(lat: 51.0, lng: 4.0),
          RouteWaypoint(lat: 51.0001, lng: 4.0001),
        ],
        coordinates: const [
          [4.0, 51.0],
          [4.3, 51.0],
          [4.3, 51.2],
          [4.0, 51.0],
        ],
        distanceM: 50000,
        elevationM: 120,
        durationS: 9000,
      ),
    );
    expect(controller.waypoints.map((point) => point.id).toSet(), {1, 2});
    expect(controller.waypoints.every((point) => point.address != null), isTrue);
    await Future<void>.delayed(Duration.zero);
    expect(previews, 0);
    expect(controller.distanceM, 50000);
    expect(controller.coordinates.length, 4);
    expect(controller.waypoints.first.address, 'Canal street');

    controller.addTap(lat: 51.1, lng: 4.1);
    await Future<void>.delayed(Duration.zero);
    expect(previews, 1);
    expect(controller.distanceM, 10);
  });
}
