import 'package:flutter_test/flutter_test.dart';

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
}
