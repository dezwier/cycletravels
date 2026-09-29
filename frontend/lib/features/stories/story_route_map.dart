import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart';

import '../../core/config/map_config.dart';
import '../../core/config/mapbox_basemap_config.dart';
import '../../shared/widgets/pulse_placeholder.dart';
import '../map/ride_geojson_cache.dart';
import '../map/ride_line_style.dart';
import '../map/two_finger_map.dart';
import '../routes/elevation_profile_chart.dart';
import '../routes/route_along.dart';
import 'story_catalog_store.dart';
import 'story_hero_layout.dart';

export '../map/two_finger_map.dart'
    show
        StoryMapTwoFingerCamera,
        MapDoubleTap,
        MapRouteHit,
        RouteScrubGestureRecognizer;

class StoryRouteMap extends StatefulWidget {
  const StoryRouteMap({
    super.key,
    required this.storyId,
    this.routeColor,
    this.cursor,
    this.onRouteTap,
    this.onSelectionCleared,
    this.onInteracting,
    this.borderRadius = 8,
  });

  final String storyId;
  final String? routeColor;
  final RouteCursor? cursor;
  final void Function({
    required String rideId,
    required double lng,
    required double lat,
  })?
  onRouteTap;
  final VoidCallback? onSelectionCleared;
  final ValueChanged<bool>? onInteracting;
  final double borderRadius;

  @override
  State<StoryRouteMap> createState() => StoryRouteMapState();
}

class StoryRouteMapState extends State<StoryRouteMap> {
  static const _sourceId = 'story-rides';
  static const _layerId = 'story-rides-line';
  static const _selectedLayerId = 'story-rides-line-selected';
  static const _cursorSourceId = 'story-rides-cursor';
  static const _cursorLayerId = 'story-rides-cursor-layer';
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
  bool _stylePending = false;
  bool _styleApplied = false;
  bool _settingUpStyle = false;
  ViewportState? _initialViewport;
  CameraOptions? _pendingCamera;
  Offset? _tapOrigin;
  int? _tapPointer;
  bool _scrubbing = false;
  String? _scrubRideId;
  List<({String id, List<List<double>> points})> _rideLines = [];
  final _doubleTap = MapDoubleTap();
  double? _centerLng;
  double? _centerLat;
  double? _zoom;
  double _padLeft = 0;
  double _padTop = 0;
  double _padRight = 0;
  double _padBottom = 0;

  @override
  void initState() {
    super.initState();
    _catalog.addListener(_onCatalogMap);
    _readCachedMap();
    unawaited(_prefetch());
  }

  @override
  void dispose() {
    _catalog.removeListener(_onCatalogMap);
    super.dispose();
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
      _stylePending = false;
      _styleApplied = false;
      _settingUpStyle = false;
      _initialViewport = null;
      _map = null;
      _hasFeatures = false;
      _readCachedMap();
    }
    if (oldWidget.storyId != widget.storyId ||
        oldWidget.routeColor != widget.routeColor) {
      unawaited(_prefetch());
    }
    if (!_sameLngLat(oldWidget.cursor?.lngLat, widget.cursor?.lngLat)) {
      unawaited(_paintCursor());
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

  void _readCachedMap() {
    final geo = _catalog.mapGeoJson(widget.storyId);
    if (geo == null) return;
    _applyGeo(geo);
    _hasFeatures = !_cache.isEmpty;
  }

  /// Disk hydration publishes the map before the network refresh finishes.
  /// Waiting on [StoryCatalogStore.ensureStory] leaves the pulse up until then.
  void _onCatalogMap() {
    final geo = _catalog.mapGeoJson(widget.storyId);
    if (geo == null) return;
    _applyGeo(geo);
    final hasFeatures = !_cache.isEmpty;
    if (!mounted) {
      _hasFeatures = hasFeatures;
      return;
    }
    if (hasFeatures != _hasFeatures) {
      setState(() => _hasFeatures = hasFeatures);
    }
    if (_ready) unawaited(_pushToMap());
  }

  Future<void> _prefetch() async {
    await _catalog.ensureStory(widget.storyId);
    if (!mounted) return;
    _onCatalogMap();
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
    _rebuildRideLines();
  }

  void _rebuildRideLines() {
    final lines = <({String id, List<List<double>> points})>[];
    for (final feature in _cache.features) {
      final id = StoryMapTap.rideIdFromFeature(feature);
      if (id == null) continue;
      final points = <List<double>>[];
      _forEachCoordinateOn(feature, (lng, lat) => points.add([lng, lat]));
      if (points.length >= 2) lines.add((id: id, points: points));
    }
    _rideLines = lines;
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
            ? const PulsePlaceholder.map()
            : RawGestureDetector(
                gestures: {
                  TwoFingerMapGestureRecognizer:
                      GestureRecognizerFactoryWithHandlers<
                        TwoFingerMapGestureRecognizer
                      >(() => TwoFingerMapGestureRecognizer(), (
                        TwoFingerMapGestureRecognizer instance,
                      ) {
                        instance
                          ..onStart = _onTwoFingerStart
                          ..onUpdate = _onTwoFingerUpdate
                          ..onEnd = _onTwoFingerEnd;
                      }),
                  RouteScrubGestureRecognizer:
                      GestureRecognizerFactoryWithHandlers<
                        RouteScrubGestureRecognizer
                      >(() => RouteScrubGestureRecognizer(), (instance) {
                        instance
                          ..hitTest = _onRoute
                          ..onStart = _onRouteScrubStart
                          ..onUpdate = _onRouteScrubAt
                          ..onEnd = _onRouteScrubEnd;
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
                    if (!_cameraReady) const PulsePlaceholder.map(),
                    if (_cameraReady)
                      ...RouteCursorReadout.onMap(
                        cursor: widget.cursor,
                        centerLng: _centerLng,
                        centerLat: _centerLat,
                        zoom: _zoom,
                        width: width,
                        height: height,
                        padLeft: _padLeft,
                        padTop: _padTop,
                        padRight: _padRight,
                        padBottom: _padBottom,
                      ),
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
    if (bounds == null) return StoryHeroLayout.placeholderMapHeight(width);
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
      final lng = camera.center?.coordinates.lng.toDouble();
      final lat = camera.center?.coordinates.lat.toDouble();
      final zoom = camera.zoom;
      if (lng != null && lat != null && zoom != null) {
        _rememberCamera(lng: lng, lat: lat, zoom: zoom, rebuild: false);
      }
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
    _emitInteracting();
  }

  void _emitInteracting() {
    widget.onInteracting?.call(_pointers >= 2 || _scrubbing);
  }

  bool _onRoute(Offset local) => _rideNear(local) != null;

  String? _rideNear(Offset local) {
    final size = context.size;
    final lng = _centerLng;
    final lat = _centerLat;
    final zoom = _zoom;
    if (size == null || lng == null || lat == null || zoom == null) {
      return null;
    }
    String? bestId;
    var best = MapRouteHit.pixelSlop;
    for (final ride in _rideLines) {
      final d = MapRouteHit.distanceToLine(
        local: local,
        coordinates: ride.points,
        centerLng: lng,
        centerLat: lat,
        zoom: zoom,
        width: size.width,
        height: size.height,
        padLeft: _padLeft,
        padTop: _padTop,
        padRight: _padRight,
        padBottom: _padBottom,
      );
      if (d <= best) {
        best = d;
        bestId = ride.id;
      }
    }
    return bestId;
  }

  void _onRouteScrubStart(Offset local) {
    _scrubbing = true;
    _scrubRideId = _rideNear(local);
    _emitInteracting();
    _onRouteScrubAt(local);
  }

  void _onRouteScrubAt(Offset local) {
    final onTap = widget.onRouteTap;
    final size = context.size;
    final rideId = _scrubRideId ?? _rideNear(local);
    if (onTap == null || size == null || rideId == null) return;
    final geo = MapRouteHit.lngLatOf(
      local: local,
      centerLng: _centerLng,
      centerLat: _centerLat,
      zoom: _zoom,
      width: size.width,
      height: size.height,
      padLeft: _padLeft,
      padTop: _padTop,
      padRight: _padRight,
      padBottom: _padBottom,
    );
    if (geo == null) return;
    onTap(rideId: rideId, lng: geo.lng, lat: geo.lat);
  }

  void _onRouteScrubEnd() {
    _scrubbing = false;
    _scrubRideId = null;
    _emitInteracting();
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
    if (!MapDoubleTap.isTap(start: origin, end: event.localPosition)) {
      _tapOrigin = null;
    }
  }

  void _onPointerUp(PointerUpEvent event) {
    final origin = _tapOrigin;
    final wasTap =
        origin != null &&
        event.pointer == _tapPointer &&
        _pointers == 1 &&
        MapDoubleTap.isTap(start: origin, end: event.localPosition);
    final position = event.localPosition;
    _handlePointerChange(-1);
    _tapOrigin = null;
    _tapPointer = null;
    if (!wasTap) return;
    if (_doubleTap.register(position)) {
      unawaited(_resetToInitialView());
      return;
    }
    unawaited(_handleRouteTap(position));
  }

  void _onPointerCancel(PointerCancelEvent event) {
    _tapOrigin = null;
    _tapPointer = null;
    _handlePointerChange(-1);
  }

  Future<void> _handleRouteTap(Offset local) async {
    final map = _map;
    if (map == null) return;
    String? rideId;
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
        rideId = StoryMapTap.rideIdFromFeature(hit?.queriedFeature.feature);
        if (rideId != null) break;
      }
    } catch (_) {}
    if (rideId != null && widget.onRouteTap != null) {
      final geo = await _lngLatFor(local);
      if (geo == null) return;
      widget.onRouteTap!(rideId: rideId, lng: geo.lng, lat: geo.lat);
      return;
    }
    if (_selectedId != null) {
      await _clearSelectionIfElsewhere(local);
    }
  }

  Future<({double lng, double lat})?> _lngLatFor(Offset local) async {
    final map = _map;
    if (map == null || _mapWidth < 2 || _mapHeight < 2) return null;
    try {
      final camera = await map.getCameraState();
      return StoryMapTwoFingerCamera.screenToLngLat(
        screen: local,
        centerLng: camera.center.coordinates.lng.toDouble(),
        centerLat: camera.center.coordinates.lat.toDouble(),
        zoom: camera.zoom,
        width: _mapWidth,
        height: _mapHeight,
        padLeft: camera.padding.left,
        padTop: camera.padding.top,
        padRight: camera.padding.right,
        padBottom: camera.padding.bottom,
      );
    } catch (_) {
      return null;
    }
  }

  static bool _sameLngLat(List<double>? a, List<double>? b) {
    if (identical(a, b)) return true;
    if (a == null || b == null || a.length < 2 || b.length < 2) {
      return a == b;
    }
    return a[0] == b[0] && a[1] == b[1];
  }

  void _rememberCamera({
    required double lng,
    required double lat,
    required double zoom,
    double padLeft = 0,
    double padTop = 0,
    double padRight = 0,
    double padBottom = 0,
    bool rebuild = true,
  }) {
    final changed =
        _centerLng != lng ||
        _centerLat != lat ||
        _zoom != zoom ||
        _padLeft != padLeft ||
        _padTop != padTop ||
        _padRight != padRight ||
        _padBottom != padBottom;
    _centerLng = lng;
    _centerLat = lat;
    _zoom = zoom;
    _padLeft = padLeft;
    _padTop = padTop;
    _padRight = padRight;
    _padBottom = padBottom;
    if (rebuild && changed && widget.cursor != null && mounted) {
      setState(() {});
    }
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

  Future<void> _resetToInitialView() async {
    if (_selectedId != null || _pendingFocus != null) {
      await clearSelection();
      return;
    }
    await _fit(animate: true);
  }

  Future<void> clearSelection() async {
    if (_selectedId == null && _pendingFocus == null) return;
    _selectedId = null;
    _pendingFocus = null;
    widget.onSelectionCleared?.call();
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
    _rememberCamera(
      lng: next.lng,
      lat: next.lat,
      zoom: next.zoom,
      padLeft: start.padding.left,
      padTop: start.padding.top,
      padRight: start.padding.right,
      padBottom: start.padding.bottom,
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

  Future<void> _onMapCreated(MapboxMap map) async {
    _map = map;
    // A cached Standard style can finish loading before the listener is
    // subscribed, so the first open never gets onStyleLoaded.
    try {
      if (_stylePending || await map.style.isStyleLoaded()) {
        await _onStyleLoaded();
      }
    } catch (_) {}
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
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _styleApplied) return;
      unawaited(_ensureStyle());
    });
  }

  Future<void> _ensureStyle() async {
    final map = _map;
    if (map == null || _styleApplied || !mounted) return;
    try {
      if (_stylePending || await map.style.isStyleLoaded()) {
        await _onStyleLoaded();
      }
    } catch (_) {}
  }

  Future<void> _onStyleLoaded() async {
    final map = _map;
    if (map == null || !mounted) {
      _stylePending = true;
      return;
    }
    if (_styleApplied || _settingUpStyle) return;
    _settingUpStyle = true;
    try {
      await _installStyle(map);
      _ready = true;
      _styleApplied = true;
      _stylePending = false;
      await _pushToMap();
      await _paintCursor();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _selectedId != null) return;
        unawaited(_fit());
      });
    } catch (_) {
    } finally {
      _settingUpStyle = false;
    }
    if (!mounted) return;
    // Leave the pulse only after style setup. A failed first setCamera
    // (platform view not sized yet) must not keep the loader up forever.
    setState(() {
      _cameraReady = true;
      _releasedViewport = true;
    });
  }

  Future<void> _installStyle(MapboxMap map) async {
    await MapboxBasemapConfig.apply(
      map,
      brightness: Theme.of(context).brightness,
      showPlaceLabels: true,
    );
    final hasSource = await map.style.styleSourceExists(_sourceId);
    if (!hasSource) {
      await map.style.addSource(
        GeoJsonSource(
          id: _sourceId,
          data: _emptyGeoJson,
          tolerance: RideLineStyle.geoJsonTolerance,
        ),
      );
    }
    await _upsertLineLayer(
      map,
      id: _layerId,
      width: RideLineStyle.lineWidth,
      opacity: _baseLineOpacity,
      borderWidth: RideLineStyle.lineBorderWidth,
    );
    await _upsertLineLayer(
      map,
      id: _selectedLayerId,
      width: RideLineStyle.selectedLineWidth,
      opacity: 1,
      borderWidth: RideLineStyle.selectedLineBorderWidth,
      filter: _idFilter(_selectedId),
    );
    if (!await map.style.styleSourceExists(_cursorSourceId)) {
      await map.style.addSource(
        GeoJsonSource(id: _cursorSourceId, data: _emptyGeoJson),
      );
    }
    final cursorColor = RideLineStyle.parse(widget.routeColor);
    final cursor = CircleLayer(
      id: _cursorLayerId,
      sourceId: _cursorSourceId,
      slot: LayerSlot.TOP,
      circleRadius: 7,
      circleColor: cursorColor.toARGB32(),
      circleStrokeWidth: 3,
      circleStrokeColor: RideLineStyle.borderColor.toARGB32(),
      circleEmissiveStrength: 1,
    );
    if (await map.style.styleLayerExists(_cursorLayerId)) {
      await map.style.updateLayer(cursor);
    } else {
      await map.style.addLayer(cursor);
    }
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
      lineBorderWidth: borderWidth,
      lineBorderColor: RideLineStyle.borderColor.toARGB32(),
    );
    final hasLayer = await map.style.styleLayerExists(id);
    if (hasLayer) {
      await map.style.updateLayer(layer);
    } else {
      await map.style.addLayer(layer);
    }
  }

  Future<void> _paintCursor() async {
    final map = _map;
    if (map == null || !_ready) return;
    try {
      final source = await map.style.getSource(_cursorSourceId);
      if (source is GeoJsonSource) {
        await source.updateGeoJSON(
          RouteAlong.pointGeoJson(widget.cursor?.lngLat),
        );
      }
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
      final lng = camera.center?.coordinates.lng.toDouble();
      final lat = camera.center?.coordinates.lat.toDouble();
      final zoom = camera.zoom;
      if (lng != null && lat != null && zoom != null) {
        _rememberCamera(lng: lng, lat: lat, zoom: zoom);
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
