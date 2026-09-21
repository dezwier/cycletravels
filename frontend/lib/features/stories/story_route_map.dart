import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart';

import '../../core/config/map_config.dart';
import '../../core/config/mapbox_basemap_config.dart';
import '../../shared/services/story_api_service.dart';
import '../map/ride_geojson_cache.dart';
import '../map/ride_line_style.dart';
import 'story_hero_layout.dart';

class StoryRouteMap extends StatefulWidget {
  const StoryRouteMap({
    super.key,
    required this.storyId,
    this.routeColor,
    this.onInteracting,
    this.borderRadius = 8,
  });

  final String storyId;
  final String? routeColor;
  final ValueChanged<bool>? onInteracting;
  final double borderRadius;

  @override
  State<StoryRouteMap> createState() => _StoryRouteMapState();
}

class _StoryRouteMapState extends State<StoryRouteMap> {
  static const _sourceId = 'story-rides';
  static const _layerId = 'story-rides-line';
  static const _emptyGeoJson = '{"type":"FeatureCollection","features":[]}';

  final StoryApiService _api = StoryApiService();
  final RideGeoJsonCache _cache = RideGeoJsonCache();
  MapboxMap? _map;
  bool _ready = false;
  bool _loading = true;
  bool _hasFeatures = false;
  int _pointers = 0;

  CameraState? _gestureCamera;
  Offset? _gestureStartFocal;
  Offset? _gestureFocal;
  double _gestureScale = 1;
  double _gestureWidth = 0;
  double _gestureHeight = 0;
  bool _cameraBusy = false;
  CameraOptions? _pendingCamera;

  @override
  void initState() {
    super.initState();
    unawaited(_prefetch());
  }

  @override
  void didUpdateWidget(covariant StoryRouteMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.storyId != widget.storyId ||
        oldWidget.routeColor != widget.routeColor) {
      unawaited(_prefetch());
    }
  }

  Future<void> _prefetch() async {
    setState(() {
      _loading = true;
      _hasFeatures = false;
    });
    try {
      final geo = await _api.storyMapGeoJson(widget.storyId);
      final features = geo['features'];
      _cache.replace(features is List ? features : const []);
      final color = widget.routeColor?.trim();
      if (color != null && color.isNotEmpty) {
        final hex = color.toUpperCase();
        for (final feature in _cache.features) {
          final properties = feature['properties'];
          if (properties is Map) {
            properties['route_color'] = hex;
          }
        }
      }
      if (!mounted) return;
      setState(() {
        _hasFeatures = !_cache.isEmpty;
        _loading = false;
      });
      if (_ready) await _pushToMap();
    } catch (_) {
      if (mounted) {
        setState(() {
          _hasFeatures = false;
          _loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth.isFinite && constraints.maxWidth > 0
            ? constraints.maxWidth
            : MediaQuery.sizeOf(context).width -
                  2 * StoryHeroLayout.cardEdgeInset;
        final height = _heightFor(width);
        final mapChild =
            !MapConfig.hasMapboxAccessToken || (!_loading && !_hasFeatures)
            ? _placeholder(context)
            : (_loading && !_hasFeatures)
            ? _placeholder(context, loading: true)
            : RawGestureDetector(
                gestures: {
                  _TwoFingerMapGestureRecognizer:
                      GestureRecognizerFactoryWithHandlers<
                        _TwoFingerMapGestureRecognizer
                      >(
                        () => _TwoFingerMapGestureRecognizer(),
                        (_TwoFingerMapGestureRecognizer instance) {
                          instance
                            ..onStart = _onTwoFingerStart
                            ..onUpdate = _onTwoFingerUpdate
                            ..onEnd = _onTwoFingerEnd;
                        },
                      ),
                },
                child: MapWidget(
                  key: ValueKey('story-map-${widget.storyId}'),
                  styleUri: MapboxStyles.STANDARD,
                  onMapCreated: _onMapCreated,
                  onStyleLoadedListener: (_) => unawaited(_onStyleLoaded()),
                ),
              );
        return ClipRRect(
          borderRadius: BorderRadius.circular(widget.borderRadius),
          child: SizedBox(
            height: height,
            width: double.infinity,
            child: Listener(
              onPointerDown: (_) => _handlePointerChange(1),
              onPointerUp: (_) => _handlePointerChange(-1),
              onPointerCancel: (_) => _handlePointerChange(-1),
              child: mapChild,
            ),
          ),
        );
      },
    );
  }

  double _heightFor(double width) {
    final bounds = _routeBounds();
    if (bounds == null) return StoryHeroLayout.minMapHeight;
    return StoryHeroLayout.mapHeightFor(
      mapWidth: width,
      mercatorAspect: StoryHeroLayout.mercatorAspect(
        minLng: bounds.minLng,
        minLat: bounds.minLat,
        maxLng: bounds.maxLng,
        maxLat: bounds.maxLat,
      ),
    );
  }

  void _handlePointerChange(int delta) {
    _pointers = (_pointers + delta).clamp(0, 8).toInt();
    widget.onInteracting?.call(_pointers >= 2);
  }

  void _onTwoFingerStart(Offset focal) {
    _gestureStartFocal = focal;
    _gestureFocal = focal;
    _gestureScale = 1;
    final size = context.size;
    _gestureWidth = size?.width ?? 0;
    _gestureHeight = size?.height ?? 0;
    unawaited(_captureGestureCamera());
  }

  void _onTwoFingerUpdate(Offset focal, double scale) {
    _gestureFocal = focal;
    _gestureScale = scale;
    _applyTwoFingerCamera();
  }

  void _onTwoFingerEnd() {
    _gestureCamera = null;
    _gestureStartFocal = null;
    _gestureFocal = null;
    _gestureScale = 1;
    _pendingCamera = null;
    final map = _map;
    if (map != null) {
      unawaited(map.setGestureInProgress(false));
    }
  }

  Future<void> _captureGestureCamera() async {
    final map = _map;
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
    final map = _map;
    final start = _gestureCamera;
    final startFocal = _gestureStartFocal;
    final focal = _gestureFocal;
    if (map == null ||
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
      padLeft: start.padding.left,
      padTop: start.padding.top,
      padRight: start.padding.right,
      padBottom: start.padding.bottom,
    );
    _enqueueCamera(
      CameraOptions(
        center: Point(coordinates: Position(next.lng, next.lat)),
        zoom: next.zoom,
        bearing: 0,
        pitch: 0,
      ),
    );
  }

  void _enqueueCamera(CameraOptions options) {
    _pendingCamera = options;
    if (_cameraBusy) return;
    unawaited(_flushCamera());
  }

  Future<void> _flushCamera() async {
    final map = _map;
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

  Widget _placeholder(BuildContext context, {bool loading = false}) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return ColoredBox(
      color: isDark ? const Color(0xFF2A2A2A) : const Color(0xFFE8E4DC),
      child: Center(
        child: loading
            ? const SizedBox(
                width: 28,
                height: 28,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : Icon(
                Icons.map_outlined,
                size: 40,
                color: isDark ? Colors.white38 : Colors.black38,
              ),
      ),
    );
  }

  Future<void> _onMapCreated(MapboxMap map) async {
    _map = map;
    try {
      await map.gestures.updateSettings(
        GesturesSettings(
          rotateEnabled: false,
          pitchEnabled: false,
          scrollEnabled: false,
          pinchToZoomEnabled: false,
          pinchPanEnabled: false,
          doubleTapToZoomInEnabled: false,
          doubleTouchToZoomOutEnabled: false,
          quickZoomEnabled: false,
          simultaneousRotateAndPinchToZoomEnabled: false,
        ),
      );
      await map.scaleBar.updateSettings(ScaleBarSettings(enabled: false));
      await map.compass.updateSettings(CompassSettings(enabled: false));
      await map.logo.updateSettings(LogoSettings(enabled: false));
      await map.attribution.updateSettings(AttributionSettings(enabled: false));
    } catch (_) {}
  }

  Future<void> _onStyleLoaded() async {
    final map = _map;
    if (map == null || !mounted) return;
    await MapboxBasemapConfig.apply(
      map,
      brightness: Theme.of(context).brightness,
      showPlaceLabels: true,
    );
    try {
      final hasSource = await map.style.styleSourceExists(_sourceId);
      if (!hasSource) {
        await map.style.addSource(
          GeoJsonSource(id: _sourceId, data: _emptyGeoJson),
        );
      }
      final layer = LineLayer(
        id: _layerId,
        sourceId: _sourceId,
        slot: LayerSlot.TOP,
        lineColorExpression: RideLineStyle.colorExpression(),
        lineOpacity: 0.92,
        lineWidthExpression: RideLineStyle.scaledWidth(RideLineStyle.lineWidth),
        lineWidthUnit: LineWidthUnit.PIXELS,
        lineEmissiveStrength: 1,
        lineElevationReference: LineElevationReference.NONE,
        lineCap: LineCap.ROUND,
        lineJoin: LineJoin.ROUND,
        lineBorderWidthExpression: RideLineStyle.scaledWidth(0.8),
        lineBorderColor: RideLineStyle.borderColor.toARGB32(),
      );
      final hasLayer = await map.style.styleLayerExists(_layerId);
      if (hasLayer) {
        await map.style.updateLayer(layer);
      } else {
        await map.style.addLayer(layer);
      }
      _ready = true;
      await _pushToMap();
    } catch (_) {}
  }

  Future<void> _pushToMap() async {
    final map = _map;
    if (map == null || !_ready || _cache.isEmpty) return;
    try {
      final source = await map.style.getSource(_sourceId);
      if (source is GeoJsonSource) {
        await source.updateGeoJSON(jsonEncode(_cache.toGeoJson()));
      }
      await _fit();
    } catch (_) {}
  }

  Future<void> _fit() async {
    final map = _map;
    if (map == null || _cache.isEmpty) return;
    final points = _routePoints();
    if (points.isEmpty) return;
    try {
      const inset = StoryHeroLayout.mapRouteInset;
      final camera = await map.cameraForCoordinatesPadding(
        points,
        CameraOptions(bearing: 0, pitch: 0),
        MbxEdgeInsets(top: inset, left: inset, bottom: inset, right: inset),
        MapConfig.maxZoom,
        null,
      );
      await map.setCamera(camera);
    } catch (_) {}
  }

  List<Point> _routePoints() {
    final points = <Point>[];
    _forEachCoordinate((lng, lat) {
      points.add(Point(coordinates: Position(lng, lat)));
    });
    return points;
  }

  ({double minLng, double minLat, double maxLng, double maxLat})?
  _routeBounds() {
    var has = false;
    var minLng = 0.0;
    var maxLng = 0.0;
    var minLat = 0.0;
    var maxLat = 0.0;
    _forEachCoordinate((lng, lat) {
      if (!has) {
        minLng = maxLng = lng;
        minLat = maxLat = lat;
        has = true;
        return;
      }
      if (lng < minLng) minLng = lng;
      if (lng > maxLng) maxLng = lng;
      if (lat < minLat) minLat = lat;
      if (lat > maxLat) maxLat = lat;
    });
    if (!has) return null;
    return (minLng: minLng, minLat: minLat, maxLng: maxLng, maxLat: maxLat);
  }

  void _forEachCoordinate(void Function(double lng, double lat) visit) {
    for (final feature in _cache.features) {
      final geometry = feature['geometry'];
      if (geometry is! Map) continue;
      final coords = geometry['coordinates'];
      if (coords is! List) continue;
      for (final raw in coords) {
        if (raw is! List || raw.length < 2) continue;
        final lng = raw[0];
        final lat = raw[1];
        if (lng is num && lat is num) {
          visit(lng.toDouble(), lat.toDouble());
        }
      }
    }
  }
}

/// Mapbox native pan is one-finger (`scrollEnabled`). Two fingers moving in
/// parallel never start a pinch, so pinch-pan does not cover this. Flutter
/// drives both two-finger pan and zoom via [setCamera].
class _TwoFingerMapGestureRecognizer extends OneSequenceGestureRecognizer {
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

/// Web-Mercator camera update for a two-finger pan + pinch on an untilted map.
@visibleForTesting
class StoryMapTwoFingerCamera {
  StoryMapTwoFingerCamera._();

  static const double tileSize = 512;

  static ({double lng, double lat, double zoom}) apply({
    required double startLng,
    required double startLat,
    required double startZoom,
    required double width,
    required double height,
    required Offset startFocal,
    required Offset currentFocal,
    required double scale,
    double padLeft = 0,
    double padTop = 0,
    double padRight = 0,
    double padBottom = 0,
  }) {
    final zoom = MapConfig.clampZoom(
      startZoom + math.log(scale.clamp(1 / 32, 32)) / math.ln2,
    );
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
