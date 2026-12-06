import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart' hide Size;

import 'two_finger_map.dart';

/// Pans and zooms a Mapbox map from a [TwoFingerMapGestureRecognizer]: wire its onStart,
/// onUpdate and onEnd to [onTwoFingerStart], [onTwoFingerUpdate] and [onTwoFingerEnd].
///
/// Camera updates are queued so only the latest one waits while a setCamera is in flight.
mixin TwoFingerCameraState<T extends StatefulWidget> on State<T> {
  CameraState? _gestureCamera;
  Offset? _gestureStartFocal;
  Offset? _gestureFocal;
  double _gestureScale = 1;
  double _gestureWidth = 0;
  double _gestureHeight = 0;
  CameraOptions? _pendingCamera;
  bool _cameraBusy = false;

  /// The map the gesture moves; null before it is created.
  MapboxMap? get cameraMap;

  double? get twoFingerMinZoom => null;
  double? get twoFingerMaxZoom => null;

  /// Adjust the gesture's centre, e.g. to keep the view inside a frame.
  ({double lng, double lat}) frameTwoFingerCenter({
    required double lng,
    required double lat,
    required double zoom,
  }) => (lng: lng, lat: lat);

  /// Called with each camera the gesture moves to.
  void onTwoFingerCamera(
    ({double lng, double lat, double zoom}) camera,
    CameraState start,
  ) {}

  bool get twoFingerActive => _gestureCamera != null;

  /// The map size when the current or last gesture started.
  Size get twoFingerSize => Size(_gestureWidth, _gestureHeight);

  void onTwoFingerStart(Offset focal) {
    _gestureStartFocal = focal;
    _gestureFocal = focal;
    _gestureScale = 1;
    final size = context.size;
    _gestureWidth = size?.width ?? 0;
    _gestureHeight = size?.height ?? 0;
    unawaited(_captureGestureCamera());
  }

  void onTwoFingerUpdate(Offset focal, double scale) {
    _gestureFocal = focal;
    _gestureScale = scale;
    _applyTwoFingerCamera();
  }

  void onTwoFingerEnd() {
    _gestureCamera = null;
    _gestureStartFocal = null;
    _gestureFocal = null;
    _gestureScale = 1;
    _pendingCamera = null;
    final map = cameraMap;
    if (map != null) unawaited(map.setGestureInProgress(false));
  }

  Future<void> _captureGestureCamera() async {
    final map = cameraMap;
    if (map == null) return;
    try {
      _gestureCamera = await map.getCameraState();
      await map.setGestureInProgress(true);
      _applyTwoFingerCamera();
    } catch (_) {
      _gestureCamera = null;
    }
  }

  void _applyTwoFingerCamera() {
    final start = _gestureCamera;
    final startFocal = _gestureStartFocal;
    final focal = _gestureFocal;
    if (cameraMap == null ||
        start == null ||
        startFocal == null ||
        focal == null ||
        _gestureWidth <= 0 ||
        _gestureHeight <= 0) {
      return;
    }
    final next = StoryMapTwoFingerCamera.apply(
      startLng: start.center.coordinates.lng.toDouble(),
      startLat: start.center.coordinates.lat.toDouble(),
      startZoom: start.zoom,
      width: _gestureWidth,
      height: _gestureHeight,
      startFocal: startFocal,
      currentFocal: focal,
      scale: _gestureScale,
      minZoom: twoFingerMinZoom,
      maxZoom: twoFingerMaxZoom,
      padLeft: start.padding.left,
      padTop: start.padding.top,
      padRight: start.padding.right,
      padBottom: start.padding.bottom,
    );
    final framed = frameTwoFingerCenter(
      lng: next.lng,
      lat: next.lat,
      zoom: next.zoom,
    );
    enqueueCamera(
      CameraOptions(
        center: Point(coordinates: Position(framed.lng, framed.lat)),
        zoom: next.zoom,
        bearing: 0,
        pitch: 0,
      ),
    );
    onTwoFingerCamera((
      lng: framed.lng,
      lat: framed.lat,
      zoom: next.zoom,
    ), start);
  }

  void enqueueCamera(CameraOptions options) {
    _pendingCamera = options;
    if (_cameraBusy) return;
    unawaited(_flushCamera());
  }

  Future<void> _flushCamera() async {
    final map = cameraMap;
    if (map == null) return;
    _cameraBusy = true;
    while (_pendingCamera != null && mounted) {
      final next = _pendingCamera!;
      _pendingCamera = null;
      try {
        await map.setCamera(next);
      } catch (_) {}
    }
    _cameraBusy = false;
  }
}
