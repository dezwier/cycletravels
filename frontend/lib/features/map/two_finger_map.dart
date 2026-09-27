import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../core/config/map_config.dart';
import '../stories/story_hero_layout.dart';

/// Mapbox native pan is one-finger. Two fingers moving together never start a
/// pinch, so Flutter drives both pan and zoom through [setCamera].
class TwoFingerMapGestureRecognizer extends OneSequenceGestureRecognizer {
  VoidCallback? onEnd;
  void Function(Offset focal)? onStart;
  void Function(Offset focal, double scale)? onUpdate;

  final Map<int, Offset> _pointers = {};
  Offset _startFocal = Offset.zero;
  double _startSpan = 1;
  bool _started = false;

  @override
  void addAllowedPointer(PointerDownEvent event) {
    startTrackingPointer(event.pointer, event.transform);
    _pointers[event.pointer] = event.localPosition;
    if (_pointers.length >= 2) {
      resolve(GestureDisposition.accepted);
    }
  }

  @override
  void handleEvent(PointerEvent event) {
    if (event is PointerDownEvent || event is PointerMoveEvent) {
      _pointers[event.pointer] = event.localPosition;
      if (_started && _pointers.length >= 2) {
        onUpdate?.call(_focal(), _span() / _startSpan);
      }
    } else if (event is PointerUpEvent || event is PointerCancelEvent) {
      _pointers.remove(event.pointer);
      stopTrackingPointer(event.pointer);
      if (_started && _pointers.length < 2) {
        _finish();
      }
    }
  }

  @override
  void acceptGesture(int pointer) {
    if (_started || _pointers.length < 2) return;
    _started = true;
    _startFocal = _focal();
    _startSpan = math.max(_span(), 1);
    onStart?.call(_startFocal);
  }

  @override
  void rejectGesture(int pointer) {
    stopTrackingPointer(pointer);
    _pointers.remove(pointer);
    if (_started && _pointers.length < 2) {
      _finish();
    }
  }

  @override
  void didStopTrackingLastPointer(int pointer) {
    _pointers.clear();
    _finish();
  }

  void _finish() {
    if (!_started) return;
    _started = false;
    onEnd?.call();
  }

  Offset _focal() {
    var sum = Offset.zero;
    for (final point in _pointers.values) {
      sum += point;
    }
    return sum / _pointers.length.toDouble();
  }

  double _span() {
    final focal = _focal();
    var total = 0.0;
    for (final point in _pointers.values) {
      total += (point - focal).distance;
    }
    return total / _pointers.length;
  }

  @override
  String get debugDescription => 'two-finger-map';
}

/// One-finger drag along a route. Accepts after slop only when [hitTest]
/// says the pointer is on the line, so it beats parent scrolling there.
class RouteScrubGestureRecognizer extends OneSequenceGestureRecognizer {
  RouteScrubGestureRecognizer({super.debugOwner});

  bool Function(Offset local)? hitTest;
  void Function(Offset local)? onStart;
  void Function(Offset local)? onUpdate;
  VoidCallback? onEnd;

  final Map<int, Offset> _pointers = {};
  Offset? _start;
  bool _started = false;

  @override
  void addAllowedPointer(PointerDownEvent event) {
    startTrackingPointer(event.pointer, event.transform);
    _pointers[event.pointer] = event.localPosition;
    if (_pointers.length == 1) {
      _start = event.localPosition;
    } else {
      resolve(GestureDisposition.rejected);
    }
  }

  @override
  void handleEvent(PointerEvent event) {
    if (event is PointerDownEvent || event is PointerMoveEvent) {
      _pointers[event.pointer] = event.localPosition;
    }
    if (_pointers.length > 1) {
      if (_started) {
        _finish();
      } else {
        resolve(GestureDisposition.rejected);
      }
      return;
    }
    if (event is PointerMoveEvent && !_started) {
      final start = _start;
      if (start == null) return;
      final current = event.localPosition;
      final onRoute =
          (hitTest?.call(start) ?? false) || (hitTest?.call(current) ?? false);
      if (onRoute && (current - start).distance >= kTouchSlop) {
        resolve(GestureDisposition.accepted);
      } else if (!onRoute && (current - start).distance >= kTouchSlop) {
        resolve(GestureDisposition.rejected);
      }
    } else if (_started && event is PointerMoveEvent) {
      onUpdate?.call(event.localPosition);
    } else if (event is PointerUpEvent || event is PointerCancelEvent) {
      _pointers.remove(event.pointer);
      stopTrackingPointer(event.pointer);
      if (_started) _finish();
    }
  }

  @override
  void acceptGesture(int pointer) {
    if (_started) return;
    final pos = _pointers[pointer] ?? _start;
    if (pos == null ||
        !((hitTest?.call(pos) ?? false) ||
            (hitTest?.call(_start ?? pos) ?? false))) {
      return;
    }
    _started = true;
    onStart?.call(pos);
  }

  @override
  void rejectGesture(int pointer) {
    stopTrackingPointer(pointer);
    _pointers.remove(pointer);
    if (_started) _finish();
  }

  @override
  void didStopTrackingLastPointer(int pointer) {
    _pointers.clear();
    _start = null;
    if (_started) _finish();
  }

  void _finish() {
    if (!_started) return;
    _started = false;
    _start = null;
    onEnd?.call();
  }

  @override
  String get debugDescription => 'route-scrub';
}

/// Pixel-space hit test for a map polyline, using the same camera math as
/// [StoryMapTwoFingerCamera].
class MapRouteHit {
  MapRouteHit._();

  static const pixelSlop = 28.0;

  static ({double lng, double lat})? lngLatOf({
    required Offset local,
    required double? centerLng,
    required double? centerLat,
    required double? zoom,
    required double width,
    required double height,
    double padLeft = 0,
    double padTop = 0,
    double padRight = 0,
    double padBottom = 0,
  }) {
    if (centerLng == null || centerLat == null || zoom == null) return null;
    if (width < 2 || height < 2) return null;
    return StoryMapTwoFingerCamera.screenToLngLat(
      screen: local,
      centerLng: centerLng,
      centerLat: centerLat,
      zoom: zoom,
      width: width,
      height: height,
      padLeft: padLeft,
      padTop: padTop,
      padRight: padRight,
      padBottom: padBottom,
    );
  }

  static bool nearLine({
    required Offset local,
    required List<List<double>> coordinates,
    required double centerLng,
    required double centerLat,
    required double zoom,
    required double width,
    required double height,
    double padLeft = 0,
    double padTop = 0,
    double padRight = 0,
    double padBottom = 0,
    double slop = pixelSlop,
  }) {
    return distanceToLine(
          local: local,
          coordinates: coordinates,
          centerLng: centerLng,
          centerLat: centerLat,
          zoom: zoom,
          width: width,
          height: height,
          padLeft: padLeft,
          padTop: padTop,
          padRight: padRight,
          padBottom: padBottom,
        ) <=
        slop;
  }

  static double distanceToLine({
    required Offset local,
    required List<List<double>> coordinates,
    required double centerLng,
    required double centerLat,
    required double zoom,
    required double width,
    required double height,
    double padLeft = 0,
    double padTop = 0,
    double padRight = 0,
    double padBottom = 0,
  }) {
    if (coordinates.length < 2 || width < 2 || height < 2) {
      return double.infinity;
    }
    var best = double.infinity;
    Offset? prev;
    for (final point in coordinates) {
      if (point.length < 2) continue;
      final screen = StoryMapTwoFingerCamera.lngLatToScreen(
        lng: point[0],
        lat: point[1],
        centerLng: centerLng,
        centerLat: centerLat,
        zoom: zoom,
        width: width,
        height: height,
        padLeft: padLeft,
        padTop: padTop,
        padRight: padRight,
        padBottom: padBottom,
      );
      if (prev != null) {
        final d = _distanceToSegment(local, prev, screen);
        if (d < best) best = d;
      }
      prev = screen;
    }
    return best;
  }

  static double _distanceToSegment(Offset point, Offset a, Offset b) {
    final ab = b - a;
    final len2 = ab.dx * ab.dx + ab.dy * ab.dy;
    if (len2 < 1e-9) return (point - a).distance;
    final t = ((point.dx - a.dx) * ab.dx + (point.dy - a.dy) * ab.dy) / len2;
    return (point - (a + ab * t.clamp(0.0, 1.0))).distance;
  }
}

/// Web-Mercator camera update for a two-finger pan + pinch on an untilted map.
class StoryMapTwoFingerCamera {
  StoryMapTwoFingerCamera._();

  static const double tileSize = 512;
  static const double minSpan = 0.0002;
  static const double padSpan = 0.01;

  static ({double lng, double lat, double zoom}) fit({
    required double minLng,
    required double minLat,
    required double maxLng,
    required double maxLat,
    required double width,
    required double height,
    double inset = StoryHeroLayout.mapRouteInset,
    double? minZoom,
    double? maxZoom,
  }) {
    var west = minLng;
    var east = maxLng;
    var south = minLat;
    var north = maxLat;
    if ((north - south).abs() < minSpan) {
      south -= padSpan;
      north += padSpan;
    }
    if ((east - west).abs() < minSpan) {
      west -= padSpan;
      east += padSpan;
    }
    final innerW = (width - 2 * inset).clamp(1.0, double.infinity);
    final innerH = (height - 2 * inset).clamp(1.0, double.infinity);
    final spanX = (_lngToX(east) - _lngToX(west)).abs().clamp(1e-12, 1.0);
    final spanY = (_latToY(south) - _latToY(north)).abs().clamp(1e-12, 1.0);
    final zoomX = math.log(innerW / (spanX * tileSize)) / math.ln2;
    final zoomY = math.log(innerH / (spanY * tileSize)) / math.ln2;
    final lo = minZoom ?? MapConfig.minZoom;
    final hi = maxZoom ?? MapConfig.maxZoom;
    return (
      lng: _xToLng((_lngToX(west) + _lngToX(east)) / 2),
      lat: _yToLat((_latToY(south) + _latToY(north)) / 2),
      zoom: math.min(zoomX, zoomY).clamp(lo, hi),
    );
  }

  static ({double lng, double lat, double zoom}) apply({
    required double startLng,
    required double startLat,
    required double startZoom,
    required double width,
    required double height,
    required Offset startFocal,
    required Offset currentFocal,
    required double scale,
    double? minZoom,
    double? maxZoom,
    double padLeft = 0,
    double padTop = 0,
    double padRight = 0,
    double padBottom = 0,
  }) {
    final zoom = (startZoom + math.log(scale.clamp(1 / 32, 32)) / math.ln2)
        .clamp(minZoom ?? MapConfig.minZoom, maxZoom ?? MapConfig.maxZoom);
    final center = Offset(
      padLeft + (width - padLeft - padRight) / 2,
      padTop + (height - padTop - padBottom) / 2,
    );
    final startWorld = tileSize * math.pow(2.0, startZoom);
    final newWorld = tileSize * math.pow(2.0, zoom);
    final startMx = _lngToX(startLng);
    final startMy = _latToY(startLat);
    final focalMx = startMx + (startFocal.dx - center.dx) / startWorld;
    final focalMy = startMy + (startFocal.dy - center.dy) / startWorld;
    return (
      lng: _xToLng(focalMx - (currentFocal.dx - center.dx) / newWorld),
      lat: _yToLat(focalMy - (currentFocal.dy - center.dy) / newWorld),
      zoom: zoom,
    );
  }

  static Offset lngLatToScreen({
    required double lng,
    required double lat,
    required double centerLng,
    required double centerLat,
    required double zoom,
    required double width,
    required double height,
    double padLeft = 0,
    double padTop = 0,
    double padRight = 0,
    double padBottom = 0,
  }) {
    final center = Offset(
      padLeft + (width - padLeft - padRight) / 2,
      padTop + (height - padTop - padBottom) / 2,
    );
    final world = tileSize * math.pow(2.0, zoom);
    return Offset(
      center.dx + (_lngToX(lng) - _lngToX(centerLng)) * world,
      center.dy + (_latToY(lat) - _latToY(centerLat)) * world,
    );
  }

  static ({double lng, double lat}) screenToLngLat({
    required Offset screen,
    required double centerLng,
    required double centerLat,
    required double zoom,
    required double width,
    required double height,
    double padLeft = 0,
    double padTop = 0,
    double padRight = 0,
    double padBottom = 0,
  }) {
    final center = Offset(
      padLeft + (width - padLeft - padRight) / 2,
      padTop + (height - padTop - padBottom) / 2,
    );
    final world = tileSize * math.pow(2.0, zoom);
    return (
      lng: _xToLng(_lngToX(centerLng) + (screen.dx - center.dx) / world),
      lat: _yToLat(_latToY(centerLat) + (screen.dy - center.dy) / world),
    );
  }

  static double _lngToX(double lng) => (lng + 180.0) / 360.0;

  static double _latToY(double lat) {
    final clamped = lat.clamp(-85.051129, 85.051129);
    final sin = math.sin(clamped * math.pi / 180.0);
    return 0.5 - math.log((1 + sin) / (1 - sin)) / (4 * math.pi);
  }

  static double _xToLng(double x) => x * 360.0 - 180.0;

  static double _yToLat(double y) {
    final n = math.pi - 2 * math.pi * y;
    return 180.0 / math.pi * math.atan(0.5 * (math.exp(n) - math.exp(-n)));
  }
}

/// Detects a second tap in the same spot within the double-tap window.
class MapDoubleTap {
  static const timeout = Duration(milliseconds: 300);
  static const slop = 24.0;
  static const tapSlop = 18.0;

  DateTime? _lastAt;
  Offset? _lastPos;

  static bool isTap({required Offset start, required Offset end}) =>
      (end - start).distance <= tapSlop;

  bool register(Offset position, {DateTime? now}) {
    final at = now ?? DateTime.now();
    final lastAt = _lastAt;
    final lastPos = _lastPos;
    _lastAt = at;
    _lastPos = position;
    if (lastAt == null || lastPos == null) return false;
    return at.difference(lastAt) <= timeout &&
        (position - lastPos).distance <= slop;
  }
}
