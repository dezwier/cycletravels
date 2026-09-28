import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:cycle_travels/features/rides/ride_route_preview.dart';
import 'package:cycle_travels/shared/cache/app_cache.dart';

void main() {
  test('painter keeps disjoint rides as separate paths', () {
    const size = Size(120, 80);
    final paths = RideRoutePainter.pathsFor(const [
      [
        [0.0, 0.0],
        [1.0, 1.0],
      ],
      [
        [10.0, 10.0],
        [11.0, 11.0],
      ],
    ], size);
    expect(paths, hasLength(2));

    Offset lastOf(Path path) {
      Offset? last;
      for (final metric in path.computeMetrics()) {
        last = metric.getTangentForOffset(metric.length)?.position;
      }
      return last!;
    }

    Offset firstOf(Path path) {
      return path.computeMetrics().first.getTangentForOffset(0)!.position;
    }

    expect(lastOf(paths.first) == firstOf(paths.last), isFalse);
  });

  test('mercator fit keeps a square geographic bbox from stretching', () {
    const size = Size(120, 80);
    final paths = RideRoutePainter.pathsFor(
      const [
        [
          [0.0, 0.0],
          [1.0, 0.0],
          [1.0, 1.0],
          [0.0, 1.0],
        ],
      ],
      size,
      mercator: true,
      bounds: const RoutePreviewBounds(
        minLng: 0,
        minLat: 0,
        maxLng: 1,
        maxLat: 1,
      ),
    );
    expect(paths, hasLength(1));
    final metrics = paths.first.computeMetrics().toList();
    expect(metrics, isNotEmpty);
    Offset at(double fraction) {
      final metric = metrics.first;
      return metric.getTangentForOffset(metric.length * fraction)!.position;
    }

    final west = at(0);
    final east = at(0.33);
    final north = at(0.66);
    expect((east.dx - west.dx).abs(), greaterThan((east.dy - west.dy).abs()));
    expect((north.dy - east.dy).abs(), greaterThan((north.dx - east.dx).abs()));
    expect(
      ((east.dx - west.dx).abs() - (north.dy - east.dy).abs()).abs(),
      lessThan(8),
    );
  });

  test('expandWest keeps the original east edge and grows west', () {
    const bounds = RoutePreviewBounds(
      minLng: 10,
      minLat: 40,
      maxLng: 20,
      maxLat: 50,
    );
    final expanded = bounds.expandWest(0.5);
    expect(expanded.maxLng, 20);
    expect(expanded.minLat, 40);
    expect(expanded.maxLat, 50);
    expect(expanded.minLng, closeTo(5, 1e-9));
  });

  test('expandEast keeps the original west edge and grows east', () {
    const bounds = RoutePreviewBounds(
      minLng: 10,
      minLat: 40,
      maxLng: 20,
      maxLat: 50,
    );
    final expanded = bounds.expandEast(0.5);
    expect(expanded.minLng, 10);
    expect(expanded.minLat, 40);
    expect(expanded.maxLat, 50);
    expect(expanded.maxLng, closeTo(25, 1e-9));
  });

  test('keeps aspect ratio and sits left of a right slot', () {
    const original = RoutePreviewBounds(
      minLng: 0,
      minLat: 0,
      maxLng: 10,
      maxLat: 10,
    );
    const pane = Size(500, 100);
    const reserved = 100.0;
    final leftover = pane.width - reserved;
    final paths = RideRoutePainter.pathsFor(
      const [
        [
          [0.0, 0.0],
          [10.0, 0.0],
          [10.0, 10.0],
        ],
      ],
      pane,
      rightReserve: reserved,
      bounds: original,
    );
    expect(paths, hasLength(1));
    final metrics = paths.first.computeMetrics().toList();
    expect(metrics, isNotEmpty);
    Offset at(double fraction) {
      final metric = metrics.first;
      return metric.getTangentForOffset(metric.length * fraction)!.position;
    }

    final west = at(0);
    final east = at(0.5);
    final north = at(1);
    expect((east.dx - west.dx).abs(), closeTo((west.dy - north.dy).abs(), 1.5));
    expect(east.dx, closeTo(leftover, 1.5));
    expect(west.dx, greaterThan(0));
  });

  test('pane viewport keeps a fixed left edge and the route by the slot', () {
    const pane = Size(500, 100);
    const reserved = 100.0;
    const leftover = 400.0;
    const narrow = RoutePreviewBounds(
      minLng: 0,
      minLat: 0,
      maxLng: 5,
      maxLat: 10,
    );
    const square = RoutePreviewBounds(
      minLng: 0,
      minLat: 0,
      maxLng: 10,
      maxLat: 10,
    );
    for (final fitted in [narrow, square]) {
      final place = RoutePreviewPlacement.fit(
        fitted,
        pane,
        rightReserve: reserved,
      )!;
      final view = place.paneViewport(pane, mercator: false);
      expect(
        (view.maxLng - view.minLng) / (view.maxLat - view.minLat),
        closeTo(pane.width / pane.height, 0.02),
      );
      final east = place.toOffset([
        fitted.maxLng,
        fitted.minLat,
      ], mercator: false);
      expect(east.dx, closeTo(leftover, 1.5));
      expect(view.minLng, lessThan(fitted.minLng + 1e-9));
      expect(view.maxLng, greaterThan(fitted.maxLng - 1e-9));
    }
  });

  test('a ride preview is composed once and kept until deleted', () async {
    final previous = AppCache.instance;
    AppCache.instance = AppCache.memory();
    addTearDown(() => AppCache.instance = previous);

    const bounds = RoutePreviewBounds(
      minLng: 4.000001,
      minLat: 51,
      maxLng: 4.1,
      maxLat: 51.1,
    );
    final stable = stablePreviewBounds(bounds);
    final key = ridePreviewCacheKey(
      activityId: 'ride-1',
      bounds: stable,
      brightness: Brightness.light,
    );
    expect(
      key,
      ridePreviewCacheKey(
        activityId: 'ride-1',
        bounds: stablePreviewBounds(bounds),
        brightness: Brightness.light,
      ),
    );

    var composed = 0;
    Future<Uint8List?> compose() async {
      composed++;
      return Uint8List.fromList([9, 9, 9]);
    }

    final first = await loadRidePreview(key: key, compose: compose);
    final second = await loadRidePreview(key: key, compose: compose);
    expect(first, orderedEquals([9, 9, 9]));
    expect(second, orderedEquals(first!));
    expect(composed, 1);
    expect(AppCache.instance.peekPreview(key), orderedEquals(first));

    await AppCache.instance.deletePreviewPrefix('ride-1/still');
    expect(AppCache.instance.peekPreview(key), orderedEquals(first));

    await AppCache.instance.deletePreviewPrefix('ride-1/map');
    expect(AppCache.instance.peekPreview(key), isNull);
    await loadRidePreview(key: key, compose: compose);
    expect(composed, 2);
  });

  test('hidden label query targets a single symbol layer', () {
    final query = hiddenLabelQuery('road-label-simple');
    expect(query, contains('layer_id=road-label-simple'));
    expect(query, contains(Uri.encodeQueryComponent('["==",1,0]')));
    expect(RegExp('setfilter').allMatches(query), hasLength(1));
  });

  testWidgets('legacy points still render a preview', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: RideRoutePreview(
            points: [
              [4.0, 51.0],
              [4.1, 51.1],
            ],
          ),
        ),
      ),
    );
    expect(find.byType(RideRoutePreview), findsOneWidget);
    expect(find.byType(CustomPaint), findsWidgets);
  });
}
