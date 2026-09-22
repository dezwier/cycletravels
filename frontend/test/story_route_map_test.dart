import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:cycle_travels/features/stories/story_hero_layout.dart';
import 'package:cycle_travels/features/stories/story_route_map.dart';

void main() {
  const width = 200.0;
  const height = 200.0;
  const center = Offset(100, 100);

  test('two-finger pan moves the camera opposite the fingers', () {
    const zoom = 10.0;
    final east = StoryMapTwoFingerCamera.apply(
      startLng: 4,
      startLat: 51,
      startZoom: zoom,
      width: width,
      height: height,
      startFocal: center,
      currentFocal: center + const Offset(80, 0),
      scale: 1,
    );
    expect(east.zoom, zoom);
    expect(east.lat, closeTo(51, 1e-6));
    expect(east.lng, lessThan(4));

    final south = StoryMapTwoFingerCamera.apply(
      startLng: 4,
      startLat: 51,
      startZoom: zoom,
      width: width,
      height: height,
      startFocal: center,
      currentFocal: center + const Offset(0, 80),
      scale: 1,
    );
    expect(south.lng, closeTo(4, 1e-6));
    expect(south.lat, greaterThan(51));
  });

  test('pinch at the map center changes zoom and keeps the center', () {
    final next = StoryMapTwoFingerCamera.apply(
      startLng: 4,
      startLat: 51,
      startZoom: 10,
      width: width,
      height: height,
      startFocal: center,
      currentFocal: center,
      scale: 2,
    );
    expect(next.zoom, 11);
    expect(next.lng, closeTo(4, 1e-9));
    expect(next.lat, closeTo(51, 1e-9));
  });

  test('pinch keeps the geographic point under the focal point', () {
    const zoom = 10.0;
    const focal = Offset(150, 80);
    final geo = StoryMapTwoFingerCamera.screenToLngLat(
      screen: focal,
      centerLng: 4,
      centerLat: 51,
      zoom: zoom,
      width: width,
      height: height,
    );
    final pinched = StoryMapTwoFingerCamera.apply(
      startLng: 4,
      startLat: 51,
      startZoom: zoom,
      width: width,
      height: height,
      startFocal: focal,
      currentFocal: focal,
      scale: 2,
    );
    expect(pinched.zoom, 11);
    final after = StoryMapTwoFingerCamera.lngLatToScreen(
      lng: geo.lng,
      lat: geo.lat,
      centerLng: pinched.lng,
      centerLat: pinched.lat,
      zoom: pinched.zoom,
      width: width,
      height: height,
    );
    expect(after.dx, closeTo(focal.dx, 0.5));
    expect(after.dy, closeTo(focal.dy, 0.5));
  });

  test('ride focus uses bounds when present', () {
    final points = StoryRideFocus.fitCoordinates(
      minLng: 4,
      minLat: 50,
      maxLng: 5,
      maxLat: 51,
      line: [
        [0, 0],
        [1, 1],
      ],
      preview: [
        [2, 2],
      ],
    );
    expect(points, [
      [4, 50],
      [5, 51],
    ]);
  });

  test('tiny ride bounds are padded so the camera can zoom in', () {
    final points = StoryRideFocus.fitCoordinates(
      minLng: 4,
      minLat: 51,
      maxLng: 4,
      maxLat: 51,
    );
    expect(points[0][0], closeTo(4 - StoryRideFocus.padSpan, 1e-9));
    expect(points[0][1], closeTo(51 - StoryRideFocus.padSpan, 1e-9));
    expect(points[1][0], closeTo(4 + StoryRideFocus.padSpan, 1e-9));
    expect(points[1][1], closeTo(51 + StoryRideFocus.padSpan, 1e-9));
  });

  test('ride focus falls back to the polyline then the preview', () {
    const line = [
      [4.1, 51.0],
      [4.2, 51.1],
    ];
    expect(StoryRideFocus.fitCoordinates(line: line), line);
    expect(
      StoryRideFocus.fitCoordinates(
        preview: [
          [3, 50],
        ],
      ),
      [
        [3, 50],
      ],
    );
    expect(StoryRideFocus.fitCoordinates(), isEmpty);
  });

  test('a small pointer move is still a tap; a drag is not', () {
    const start = Offset(40, 40);
    expect(
      StoryMapTap.isTap(start: start, end: start + const Offset(4, 4)),
      isTrue,
    );
    expect(
      StoryMapTap.isTap(start: start, end: start + const Offset(40, 0)),
      isFalse,
    );
  });

  test('two taps in the same spot count as a double tap', () {
    final detector = MapDoubleTap();
    const point = Offset(40, 40);
    final first = DateTime.utc(2026, 1, 1, 12);
    expect(detector.register(point, now: first), isFalse);
    expect(
      detector.register(
        point + const Offset(4, 2),
        now: first.add(const Duration(milliseconds: 180)),
      ),
      isTrue,
    );
  });

  test('a slow or distant second tap is not a double tap', () {
    final detector = MapDoubleTap();
    const point = Offset(40, 40);
    final first = DateTime.utc(2026, 1, 1, 12);
    expect(detector.register(point, now: first), isFalse);
    expect(
      detector.register(
        point,
        now: first.add(const Duration(milliseconds: 500)),
      ),
      isFalse,
    );
    expect(
      detector.register(
        point + const Offset(80, 0),
        now: first.add(const Duration(milliseconds: 700)),
      ),
      isFalse,
    );
  });

  test('ride id is read from the feature or its properties', () {
    expect(StoryMapTap.rideIdFromFeature({'id': 'ride-1'}), 'ride-1');
    expect(
      StoryMapTap.rideIdFromFeature({
        'properties': {'id': 'ride-2'},
      }),
      'ride-2',
    );
    expect(StoryMapTap.rideIdFromFeature({}), isNull);
  });

  test('fit uses the padded widget size so the route fills the card', () {
    const inset = StoryHeroLayout.mapRouteInset;
    final tight = StoryMapTwoFingerCamera.fit(
      minLng: 4,
      minLat: 50,
      maxLng: 5,
      maxLat: 51,
      width: 200,
      height: 200,
      inset: inset,
    );
    final wide = StoryMapTwoFingerCamera.fit(
      minLng: 4,
      minLat: 50,
      maxLng: 5,
      maxLat: 51,
      width: 400,
      height: 400,
      inset: inset,
    );
    expect(tight.lng, closeTo(4.5, 1e-6));
    expect(tight.lat, inInclusiveRange(50, 51));
    expect(wide.zoom, greaterThan(tight.zoom));

    final southWest = StoryMapTwoFingerCamera.lngLatToScreen(
      lng: 4,
      lat: 50,
      centerLng: tight.lng,
      centerLat: tight.lat,
      zoom: tight.zoom,
      width: 200,
      height: 200,
    );
    final northEast = StoryMapTwoFingerCamera.lngLatToScreen(
      lng: 5,
      lat: 51,
      centerLng: tight.lng,
      centerLat: tight.lat,
      zoom: tight.zoom,
      width: 200,
      height: 200,
    );
    expect(southWest.dx, greaterThanOrEqualTo(inset - 1.5));
    expect(northEast.dx, lessThanOrEqualTo(200 - inset + 1.5));
    expect(northEast.dy, greaterThanOrEqualTo(inset - 1.5));
    expect(southWest.dy, lessThanOrEqualTo(200 - inset + 1.5));
    final flushX =
        (southWest.dx - inset).abs() < 2 ||
        (200 - inset - northEast.dx).abs() < 2;
    final flushY =
        (northEast.dy - inset).abs() < 2 ||
        (200 - inset - southWest.dy).abs() < 2;
    expect(flushX || flushY, isTrue);
  });

  test('fit pads a point so the camera can zoom in', () {
    final point = StoryMapTwoFingerCamera.fit(
      minLng: 4,
      minLat: 51,
      maxLng: 4,
      maxLat: 51,
      width: 200,
      height: 200,
    );
    final padded = StoryMapTwoFingerCamera.fit(
      minLng: 4 - StoryRideFocus.padSpan,
      minLat: 51 - StoryRideFocus.padSpan,
      maxLng: 4 + StoryRideFocus.padSpan,
      maxLat: 51 + StoryRideFocus.padSpan,
      width: 200,
      height: 200,
    );
    expect(point.zoom, closeTo(padded.zoom, 1e-9));
    expect(point.zoom, greaterThan(8));
  });

  test('map route hit is true on the line and false far from it', () {
    const coords = [
      [3.0, 51.0],
      [5.0, 51.0],
    ];
    expect(
      MapRouteHit.nearLine(
        local: const Offset(100, 100),
        coordinates: coords,
        centerLng: 4,
        centerLat: 51,
        zoom: 8,
        width: 200,
        height: 200,
      ),
      isTrue,
    );
    expect(
      MapRouteHit.nearLine(
        local: const Offset(100, 20),
        coordinates: coords,
        centerLng: 4,
        centerLat: 51,
        zoom: 8,
        width: 200,
        height: 200,
      ),
      isFalse,
    );
  });

  testWidgets('route scrub accepts an on-route drag and rejects off-route', (
    tester,
  ) async {
    var onRouteStarted = false;
    var offRouteStarted = false;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: RawGestureDetector(
            behavior: HitTestBehavior.opaque,
            gestures: {
              RouteScrubGestureRecognizer:
                  GestureRecognizerFactoryWithHandlers<
                    RouteScrubGestureRecognizer
                  >(() => RouteScrubGestureRecognizer(), (instance) {
                    instance.hitTest = (_) => true;
                    instance.onStart = (_) => onRouteStarted = true;
                  }),
              VerticalDragGestureRecognizer:
                  GestureRecognizerFactoryWithHandlers<
                    VerticalDragGestureRecognizer
                  >(() => VerticalDragGestureRecognizer(), (_) {}),
            },
            child: const SizedBox.expand(),
          ),
        ),
      ),
    );
    final onRoute = await tester.startGesture(const Offset(100, 100));
    await onRoute.moveBy(const Offset(30, 0));
    await tester.pump();
    expect(onRouteStarted, isTrue);
    await onRoute.up();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: RawGestureDetector(
            behavior: HitTestBehavior.opaque,
            gestures: {
              RouteScrubGestureRecognizer:
                  GestureRecognizerFactoryWithHandlers<
                    RouteScrubGestureRecognizer
                  >(() => RouteScrubGestureRecognizer(), (instance) {
                    instance.hitTest = (_) => false;
                    instance.onStart = (_) => offRouteStarted = true;
                  }),
              VerticalDragGestureRecognizer:
                  GestureRecognizerFactoryWithHandlers<
                    VerticalDragGestureRecognizer
                  >(() => VerticalDragGestureRecognizer(), (_) {}),
            },
            child: const SizedBox.expand(),
          ),
        ),
      ),
    );
    final offRoute = await tester.startGesture(const Offset(100, 100));
    await offRoute.moveBy(const Offset(30, 0));
    await tester.pump();
    expect(offRouteStarted, isFalse);
    await offRoute.up();
  });
}
