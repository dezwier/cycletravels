import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart';

import '../../core/config/map_config.dart';
import '../../core/config/mapbox_basemap_config.dart';
import '../map/ride_geojson_cache.dart';
import '../map/ride_line_style.dart';
import 'story_catalog_store.dart';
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
  State<StoryRouteMap> createState() => StoryRouteMapState();
}

class StoryRouteMapState extends State<StoryRouteMap> {
  static const _sourceId = 'story-rides';
  static const _layerId = 'story-rides-line';
  static const _selectedLayerId = 'story-rides-line-selected';
  static const _emptyGeoJson = '{"type":"FeatureCollection","features":[]}';

  final StoryCatalogStore _catalog = StoryCatalogStore.instance;
  final RideGeoJsonCache _cache = RideGeoJsonCache();
  MapboxMap? _map;
  bool _ready = false;
  bool _hasFeatures = false;
  int _pointers = 0;
  String? _selectedId;
  _PendingRideFocus? _pendingFocus;

  CameraState? _gestureCamera;
  Offset? _gestureStartFocal;
  Offset? _gestureFocal;
  double _gestureScale = 1;
  double _gestureWidth = 0;
  double _gestureHeight = 0;
  double _mapWidth = 0;
  double _mapHeight = 0;
  bool _cameraBusy = false;
  bool _cameraReady = false;
  bool _releasedViewport = false;
  ViewportState? _initialViewport;
  CameraOptions? _pendingCamera;
  Offset? _tapOrigin;
  int? _tapPointer;

  @override
  void initState() {
    super.initState();
    final cached = _catalog.mapGeoJson(widget.storyId);
    if (cached != null) {
      _applyGeo(cached);
      _hasFeatures = !_cache.isEmpty;
    }
    unawaited(_prefetch());
  }

  @override
  void didUpdateWidget(covariant StoryRouteMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.storyId != widget.storyId) {
      _selectedId = null;
      _pendingFocus = null;
      _ready = false;
      _cameraReady = false;
      _releasedViewport = false;
      _initialViewport = null;
      _map = null;
      _hasFeatures = false;
      final cached = _catalog.mapGeoJson(widget.storyId);
      if (cached != null) {
        _applyGeo(cached);
        _hasFeatures = !_cache.isEmpty;
      }
    }
    if (oldWidget.storyId != widget.storyId ||
        oldWidget.routeColor != widget.routeColor) {
      unawaited(_prefetch());
    }
  }

  Future<void> focusRide({
    required String rideId,
    double? minLat,
    double? maxLat,
    double? minLng,
    double? maxLng,
    List<List<double>> preview = const [],
  }) async {
    final pending = _PendingRideFocus(
      rideId: rideId,
      minLat: minLat,
      maxLat: maxLat,
      minLng: minLng,
      maxLng: maxLng,
      preview: preview,
    );
    _selectedId = rideId;
    if (!_ready || _map == null) {
      _pendingFocus = pending;
      return;
    }
    _pendingFocus = null;
    await _applySelectionStyle();
    await _fitRide(pending, animate: true);
  }

  Future<void> _prefetch() async {
    await _catalog.ensureStory(widget.storyId);
    final geo = _catalog.mapGeoJson(widget.storyId);
    if (geo != null) {
      _applyGeo(geo);
    }
    if (!mounted) return;
    setState(() {
      _hasFeatures = !_cache.isEmpty;
    });
    if (_ready) await _pushToMap();
  }

  void _applyGeo(Map<String, dynamic> geo) {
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
        _rememberSize(width, height);
        final mapChild = !MapConfig.hasMapboxAccessToken || !_hasFeatures
            ? _placeholder(context)
            : RawGestureDetector(
                gestures: {
                  _TwoFingerMapGestureRecognizer:
                      GestureRecognizerFactoryWithHandlers<
                        _TwoFingerMapGestureRecognizer
                      >(() => _TwoFingerMapGestureRecognizer(), (
                        _TwoFingerMapGestureRecognizer instance,
                      ) {
                        instance
                          ..onStart = _onTwoFingerStart
                          ..onUpdate = _onTwoFingerUpdate
                          ..onEnd = _onTwoFingerEnd;
                      }),
                },
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    MapWidget(
                      key: ValueKey('story-map-${widget.storyId}'),
                      styleUri: MapboxStyles.STANDARD,
                      viewport: _releasedViewport
                          ? const IdleViewportState()
                          : _viewportForSize(width, height),
                      onMapCreated: _onMapCreated,
                      onStyleLoadedListener: (_) => unawaited(_onStyleLoaded()),
                    ),
                    if (!_cameraReady) _placeholder(context, loading: true),
                  ],
                ),
              );
        return ClipRRect(
          borderRadius: BorderRadius.circular(widget.borderRadius),
          child: SizedBox(
            height: height,
            width: double.infinity,
            child: Listener(
              onPointerDown: _onPointerDown,
              onPointerMove: _onPointerMove,
              onPointerUp: _onPointerUp,
              onPointerCancel: _onPointerCancel,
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

  void _rememberSize(double width, double height) {
    final changed =
        (width - _mapWidth).abs() > 0.5 || (height - _mapHeight).abs() > 0.5;
    _mapWidth = width;
    _mapHeight = height;
    if (changed && _ready && _selectedId == null && _gestureCamera == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        unawaited(_fit());
      });
    }
  }

  ViewportState _viewportForSize(double width, double height) {
    final camera = _cameraOptionsFor(
      _routeBounds(),
      width: width,
      height: height,
    );
    if (camera != null) {
      _initialViewport ??= CameraViewportState(
        center: camera.center,
        zoom: camera.zoom,
        bearing: 0,
        pitch: 0,
      );
    }
    return _initialViewport ?? const IdleViewportState();
  }

  void _handlePointerChange(int delta) {
    _pointers = (_pointers + delta).clamp(0, 8).toInt();
    widget.onInteracting?.call(_pointers >= 2);
  }

  void _onPointerDown(PointerDownEvent event) {
    _handlePointerChange(1);
    if (_pointers == 1) {
      _tapOrigin = event.localPosition;
      _tapPointer = event.pointer;
    } else {
      _tapOrigin = null;
      _tapPointer = null;
    }
  }

  void _onPointerMove(PointerMoveEvent event) {
    final origin = _tapOrigin;
    if (origin == null) return;
    if (!StoryMapTap.isTap(start: origin, end: event.localPosition)) {
      _tapOrigin = null;
    }
  }

  void _onPointerUp(PointerUpEvent event) {
    final origin = _tapOrigin;
    final wasTap =
        origin != null &&
        event.pointer == _tapPointer &&
        _pointers == 1 &&
        _selectedId != null &&
        StoryMapTap.isTap(start: origin, end: event.localPosition);
    _handlePointerChange(-1);
    _tapOrigin = null;
    _tapPointer = null;
    if (wasTap) {
      unawaited(_clearSelectionIfElsewhere(event.localPosition));
    }
  }

  void _onPointerCancel(PointerCancelEvent event) {
    _tapOrigin = null;
    _tapPointer = null;
    _handlePointerChange(-1);
  }

  Future<void> _clearSelectionIfElsewhere(Offset local) async {
    if (_selectedId == null) return;
    final map = _map;
    if (map != null) {
      try {
        const radius = StoryMapTap.hitRadius;
        final hits = await map.queryRenderedFeatures(
          RenderedQueryGeometry.fromScreenBox(
            ScreenBox(
              min: ScreenCoordinate(x: local.dx - radius, y: local.dy - radius),
              max: ScreenCoordinate(x: local.dx + radius, y: local.dy + radius),
            ),
          ),
          RenderedQueryOptions(
            layerIds: [_layerId, _selectedLayerId],
            filter: null,
          ),
        );
        for (final hit in hits) {
          final id = StoryMapTap.rideIdFromFeature(hit?.queriedFeature.feature);
          if (id == _selectedId) return;
        }
      } catch (_) {}
    }
    await clearSelection();
  }

  Future<void> clearSelection() async {
    if (_selectedId == null && _pendingFocus == null) return;
    _selectedId = null;
    _pendingFocus = null;
    await _applySelectionStyle();
    await _fit(animate: true);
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
            ? const SizedBox.shrink()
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
    await _fit();
    if (mounted) {
      setState(() => _releasedViewport = true);
    }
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
      await _upsertLineLayer(
        map,
        id: _layerId,
        width: RideLineStyle.lineWidth,
        opacity: _baseLineOpacity,
        borderWidth: 0.8,
      );
      await _upsertLineLayer(
        map,
        id: _selectedLayerId,
        width: RideLineStyle.selectedLineWidth,
        opacity: 1,
        borderWidth: 1.4,
        filter: _idFilter(_selectedId),
      );
      _ready = true;
      await _pushToMap();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _selectedId != null) return;
        unawaited(_fit());
      });
    } catch (_) {}
  }

  Future<void> _upsertLineLayer(
    MapboxMap map, {
    required String id,
    required double width,
    required double opacity,
    required double borderWidth,
    List<Object>? filter,
  }) async {
    final layer = LineLayer(
      id: id,
      sourceId: _sourceId,
      slot: LayerSlot.TOP,
      filter: filter,
      lineColorExpression: RideLineStyle.colorExpression(),
      lineOpacity: opacity,
      lineWidthExpression: RideLineStyle.scaledWidth(width),
      lineWidthUnit: LineWidthUnit.PIXELS,
      lineEmissiveStrength: 1,
      lineElevationReference: LineElevationReference.NONE,
      lineCap: LineCap.ROUND,
      lineJoin: LineJoin.ROUND,
      lineBorderWidthExpression: RideLineStyle.scaledWidth(borderWidth),
      lineBorderColor: RideLineStyle.borderColor.toARGB32(),
    );
    final hasLayer = await map.style.styleLayerExists(id);
    if (hasLayer) {
      await map.style.updateLayer(layer);
    } else {
      await map.style.addLayer(layer);
    }
  }

  Future<void> _pushToMap() async {
    final map = _map;
    if (map == null || !_ready || _cache.isEmpty) return;
    try {
      final source = await map.style.getSource(_sourceId);
      if (source is GeoJsonSource) {
        await source.updateGeoJSON(jsonEncode(_cache.toGeoJson()));
      }
      final pending = _pendingFocus;
      if (pending != null) {
        _pendingFocus = null;
        _selectedId = pending.rideId;
        await _applySelectionStyle();
        await _fitRide(pending, animate: false);
        return;
      }
      if (_selectedId != null) {
        await _applySelectionStyle();
        return;
      }
      await _fit();
    } catch (_) {}
  }

  double get _baseLineOpacity => _selectedId == null
      ? RideLineStyle.lineOpacity
      : RideLineStyle.dimmedLineOpacity;

  Future<void> _applySelectionStyle() async {
    final map = _map;
    if (map == null) return;
    try {
      await map.style.setStyleLayerProperty(
        _layerId,
        'line-opacity',
        _baseLineOpacity,
      );
      await map.style.setStyleLayerProperty(
        _selectedLayerId,
        'filter',
        _idFilter(_selectedId),
      );
    } catch (_) {}
  }

  static List<Object> _idFilter(String? id) => [
    '==',
    ['get', 'id'],
    id ?? '',
  ];

  Future<void> _fit({bool animate = false}) async {
    if (_cache.isEmpty) return;
    await _setCameraToBounds(_routeBounds(), animate: animate);
  }

  Future<void> _fitRide(_PendingRideFocus ride, {required bool animate}) async {
    final points = StoryRideFocus.fitCoordinates(
      minLat: ride.minLat,
      maxLat: ride.maxLat,
      minLng: ride.minLng,
      maxLng: ride.maxLng,
      preview: ride.preview,
      line: _lineCoordinates(ride.rideId),
    );
    if (points.isEmpty) {
      await _fit();
      return;
    }
    await _setCameraToBounds(_boundsOfPairs(points), animate: animate);
  }

  Future<void> _setCameraToBounds(
    ({double minLng, double minLat, double maxLng, double maxLat})? bounds, {
    required bool animate,
  }) async {
    final map = _map;
    final camera = _cameraOptionsFor(
      bounds,
      width: _mapWidth,
      height: _mapHeight,
    );
    if (map == null || camera == null) return;
    try {
      if (animate) {
        await map.flyTo(camera, MapAnimationOptions(duration: 550));
      } else {
        await map.setCamera(camera);
      }
      if (mounted && !_cameraReady) {
        setState(() => _cameraReady = true);
      } else {
        _cameraReady = true;
      }
    } catch (_) {}
  }

  CameraOptions? _cameraOptionsFor(
    ({double minLng, double minLat, double maxLng, double maxLat})? bounds, {
    required double width,
    required double height,
  }) {
    if (bounds == null || width < 2 || height < 2) return null;
    final camera = StoryMapTwoFingerCamera.fit(
      minLng: bounds.minLng,
      minLat: bounds.minLat,
      maxLng: bounds.maxLng,
      maxLat: bounds.maxLat,
      width: width,
      height: height,
    );
    return CameraOptions(
      center: Point(coordinates: Position(camera.lng, camera.lat)),
      zoom: camera.zoom,
      bearing: 0,
      pitch: 0,
    );
  }

  static ({double minLng, double minLat, double maxLng, double maxLat})?
  _boundsOfPairs(List<List<double>> points) {
    var has = false;
    var minLng = 0.0;
    var maxLng = 0.0;
    var minLat = 0.0;
    var maxLat = 0.0;
    for (final pair in points) {
      if (pair.length < 2) continue;
      final lng = pair[0];
      final lat = pair[1];
      if (!has) {
        minLng = maxLng = lng;
        minLat = maxLat = lat;
        has = true;
        continue;
      }
      if (lng < minLng) minLng = lng;
      if (lng > maxLng) maxLng = lng;
      if (lat < minLat) minLat = lat;
      if (lat > maxLat) maxLat = lat;
    }
    if (!has) return null;
    return (minLng: minLng, minLat: minLat, maxLng: maxLng, maxLat: maxLat);
  }

  List<List<double>>? _lineCoordinates(String id) {
    final feature = _cache.featureById(id);
    if (feature == null) return null;
    final points = <List<double>>[];
    _forEachCoordinateOn(feature, (lng, lat) => points.add([lng, lat]));
    return points.isEmpty ? null : points;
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
      _forEachCoordinateOn(feature, visit);
    }
  }

  void _forEachCoordinateOn(
    Map<String, dynamic> feature,
    void Function(double lng, double lat) visit,
  ) {
    final geometry = feature['geometry'];
    if (geometry is! Map) return;
    _visitCoords(geometry['coordinates'], visit);
  }

  void _visitCoords(Object? raw, void Function(double lng, double lat) visit) {
    if (raw is! List || raw.isEmpty) return;
    if (raw[0] is num && raw.length >= 2 && raw[1] is num) {
      visit((raw[0] as num).toDouble(), (raw[1] as num).toDouble());
      return;
    }
    for (final child in raw) {
      _visitCoords(child, visit);
    }
  }
}

class _PendingRideFocus {
  const _PendingRideFocus({
    required this.rideId,
    this.minLat,
    this.maxLat,
    this.minLng,
    this.maxLng,
    this.preview = const [],
  });

  final String rideId;
  final double? minLat;
  final double? maxLat;
  final double? minLng;
  final double? maxLng;
  final List<List<double>> preview;
}

/// Camera target for focusing one story ride inside the drawer map.
@visibleForTesting
class StoryRideFocus {
  StoryRideFocus._();

  static const minSpan = 0.0002;
  static const padSpan = 0.01;

  static List<List<double>> fitCoordinates({
    double? minLat,
    double? maxLat,
    double? minLng,
    double? maxLng,
    List<List<double>> preview = const [],
    List<List<double>>? line,
  }) {
    if (minLat != null && maxLat != null && minLng != null && maxLng != null) {
      var south = minLat;
      var north = maxLat;
      var west = minLng;
      var east = maxLng;
      if ((north - south).abs() < minSpan) {
        south -= padSpan;
        north += padSpan;
      }
      if ((east - west).abs() < minSpan) {
        west -= padSpan;
        east += padSpan;
      }
      return [
        [west, south],
        [east, north],
      ];
    }
    if (line != null && line.isNotEmpty) return line;
    return preview;
  }
}

/// Single-finger tap vs drawer scroll, and ride ids from Mapbox query hits.
@visibleForTesting
class StoryMapTap {
  StoryMapTap._();

  static const slop = 18.0;
  static const hitRadius = 24.0;

  static bool isTap({required Offset start, required Offset end}) =>
      (end - start).distance <= slop;

  static String? rideIdFromFeature(Map? feature) {
    if (feature == null) return null;
    final id = feature['id'];
    if (id != null && '$id'.isNotEmpty && '$id' != 'null') return '$id';
    final props = feature['properties'];
    if (props is Map && props['id'] != null && '${props['id']}' != 'null') {
      return '${props['id']}';
    }
    return null;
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

  static ({double lng, double lat, double zoom}) fit({
    required double minLng,
    required double minLat,
    required double maxLng,
    required double maxLat,
    required double width,
    required double height,
    double inset = StoryHeroLayout.mapRouteInset,
  }) {
    var west = minLng;
    var east = maxLng;
    var south = minLat;
    var north = maxLat;
    if ((north - south).abs() < StoryRideFocus.minSpan) {
      south -= StoryRideFocus.padSpan;
      north += StoryRideFocus.padSpan;
    }
    if ((east - west).abs() < StoryRideFocus.minSpan) {
      west -= StoryRideFocus.padSpan;
      east += StoryRideFocus.padSpan;
    }
    final innerW = (width - 2 * inset).clamp(1.0, double.infinity);
    final innerH = (height - 2 * inset).clamp(1.0, double.infinity);
    final spanX = (_lngToX(east) - _lngToX(west)).abs().clamp(1e-12, 1.0);
    final spanY = (_latToY(south) - _latToY(north)).abs().clamp(1e-12, 1.0);
    final zoomX = math.log(innerW / (spanX * tileSize)) / math.ln2;
    final zoomY = math.log(innerH / (spanY * tileSize)) / math.ln2;
    return (
      lng: _xToLng((_lngToX(west) + _lngToX(east)) / 2),
      lat: _yToLat((_latToY(south) + _latToY(north)) / 2),
      zoom: MapConfig.clampZoom(math.min(zoomX, zoomY)),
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
