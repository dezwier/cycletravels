import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart';

import '../../core/config/map_config.dart';
import '../../core/config/mapbox_basemap_config.dart';
import '../../shared/widgets/pulse_placeholder.dart';
import '../map/ride_line_style.dart';
import '../map/two_finger_map.dart';
import '../stories/story_hero_layout.dart';
import 'elevation_profile_chart.dart';
import 'route_along.dart';
import 'waypoint_insert.dart';
import 'waypoint_map_style.dart';

/// One ride or route, with waypoint dots, inside a scrollable screen.
/// Two fingers pan and zoom; one finger scrolls the screen.
class TrackDetailMap extends StatefulWidget {
  const TrackDetailMap({
    super.key,
    required this.coordinates,
    this.waypoints = const [],
    this.routeColor,
    this.minLat,
    this.maxLat,
    this.minLng,
    this.maxLng,
    this.cursor,
    this.selectedWaypoint,
    this.onWaypointTap,
    this.onRouteTap,
    this.onInteracting,
    this.loading = false,
  });

  final List<List<double>> coordinates;
  final List<RouteWaypoint> waypoints;
  final String? routeColor;
  final double? minLat;
  final double? maxLat;
  final double? minLng;
  final double? maxLng;
  final RouteCursor? cursor;
  final int? selectedWaypoint;
  final ValueChanged<int>? onWaypointTap;
  final void Function({required double lng, required double lat})? onRouteTap;
  final ValueChanged<bool>? onInteracting;
  final bool loading;

  @override
  State<TrackDetailMap> createState() => _TrackDetailMapState();
}

class _TrackDetailMapState extends State<TrackDetailMap> {
  static const _lineSource = 'track-detail-line';
  static const _pointSource = 'track-detail-points';
  static const _lineLayer = 'track-detail-line-layer';
  static const _circleLayer = 'track-detail-circles';
  static const _labelLayer = 'track-detail-labels';
  static const _iconLayer = 'track-detail-waypoint-icons';
  static const _cursorSource = 'track-detail-cursor';
  static const _cursorLayer = 'track-detail-cursor-layer';
  static const _empty = '{"type":"FeatureCollection","features":[]}';

  MapboxMap? _map;
  bool _ready = false;
  bool _cameraReady = false;
  int _pointers = 0;
  CameraState? _gestureCamera;
  Offset? _gestureStartFocal;
  Offset? _gestureFocal;
  double _gestureScale = 1;
  double _gestureWidth = 0;
  double _gestureHeight = 0;
  CameraOptions? _pendingCamera;
  bool _cameraBusy = false;
  ViewportState? _initialViewport;
  bool _releasedViewport = false;
  Offset? _tapOrigin;
  int? _tapPointer;
  bool _scrubbing = false;
  final _doubleTap = MapDoubleTap();
  double? _centerLng;
  double? _centerLat;
  double? _zoom;
  double _padLeft = 0;
  double _padTop = 0;
  double _padRight = 0;
  double _padBottom = 0;

  bool get _hasLine => widget.coordinates.length >= 2;

  @override
  void didUpdateWidget(covariant TrackDetailMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.coordinates != widget.coordinates ||
        oldWidget.waypoints != widget.waypoints ||
        oldWidget.routeColor != widget.routeColor ||
        oldWidget.selectedWaypoint != widget.selectedWaypoint) {
      unawaited(_paint());
      if (oldWidget.routeColor != widget.routeColor) {
        final map = _map;
        if (map != null) unawaited(_ensureSources(map));
      }
      if (oldWidget.coordinates != widget.coordinates) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) unawaited(_fit());
        });
      }
    }
    if (!_sameLngLat(oldWidget.cursor?.lngLat, widget.cursor?.lngLat)) {
      unawaited(_paintCursor());
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth.isFinite && constraints.maxWidth > 0
            ? constraints.maxWidth
            : MediaQuery.sizeOf(context).width - 32;
        final height = _heightFor(width);
        final showMap =
            MapConfig.hasMapboxAccessToken && _hasLine && !widget.loading;
        final mapChild = !showMap
            ? const PulsePlaceholder.map()
            : RawGestureDetector(
                gestures: {
                  TwoFingerMapGestureRecognizer:
                      GestureRecognizerFactoryWithHandlers<
                        TwoFingerMapGestureRecognizer
                      >(() => TwoFingerMapGestureRecognizer(), (instance) {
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
                      key: const ValueKey('track-detail-map'),
                      styleUri: MapboxStyles.STANDARD,
                      viewport: _releasedViewport
                          ? const IdleViewportState()
                          : _viewportFor(width, height),
                      onMapCreated: _onMapCreated,
                      onStyleLoadedListener: (_) => unawaited(_onStyleLoaded()),
                    ),
                    if (!_cameraReady) const PulsePlaceholder.map(),
                    if (_cameraReady) ..._cursorOverlays(width, height),
                  ],
                ),
              );
        return ClipRRect(
          borderRadius: BorderRadius.circular(8),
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
    final bounds = _bounds();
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

  _Bounds? _bounds() {
    final minLat = widget.minLat;
    final maxLat = widget.maxLat;
    final minLng = widget.minLng;
    final maxLng = widget.maxLng;
    if (minLat != null && maxLat != null && minLng != null && maxLng != null) {
      return _Bounds(
        minLat: minLat,
        maxLat: maxLat,
        minLng: minLng,
        maxLng: maxLng,
      );
    }
    if (widget.coordinates.length < 2) return null;
    var south = widget.coordinates.first[1];
    var north = south;
    var west = widget.coordinates.first[0];
    var east = west;
    for (final point in widget.coordinates) {
      west = mathMin(west, point[0]);
      east = mathMax(east, point[0]);
      south = mathMin(south, point[1]);
      north = mathMax(north, point[1]);
    }
    return _Bounds(minLat: south, maxLat: north, minLng: west, maxLng: east);
  }

  ViewportState _viewportFor(double width, double height) {
    final bounds = _bounds();
    if (bounds == null) return const IdleViewportState();
    final camera = StoryMapTwoFingerCamera.fit(
      minLng: bounds.minLng,
      minLat: bounds.minLat,
      maxLng: bounds.maxLng,
      maxLat: bounds.maxLat,
      width: width,
      height: height,
    );
    _rememberCamera(
      lng: camera.lng,
      lat: camera.lat,
      zoom: camera.zoom,
      rebuild: false,
    );
    _initialViewport ??= CameraViewportState(
      center: Point(coordinates: Position(camera.lng, camera.lat)),
      zoom: camera.zoom,
      bearing: 0,
      pitch: 0,
    );
    return _initialViewport!;
  }

  void _pointersChanged(int delta) {
    _pointers = (_pointers + delta).clamp(0, 8);
    _emitInteracting();
  }

  void _emitInteracting() {
    widget.onInteracting?.call(_pointers >= 2 || _scrubbing);
  }

  bool _onRoute(Offset local) {
    final size = context.size;
    final lng = _centerLng;
    final lat = _centerLat;
    final zoom = _zoom;
    if (size == null || lng == null || lat == null || zoom == null) {
      return false;
    }
    return MapRouteHit.nearLine(
      local: local,
      coordinates: widget.coordinates,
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
  }

  void _onRouteScrubStart(Offset local) {
    _scrubbing = true;
    _emitInteracting();
    _onRouteScrubAt(local);
  }

  void _onRouteScrubAt(Offset local) {
    final onTap = widget.onRouteTap;
    final size = context.size;
    if (onTap == null || size == null) return;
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
    onTap(lng: geo.lng, lat: geo.lat);
  }

  void _onRouteScrubEnd() {
    _scrubbing = false;
    _emitInteracting();
  }

  void _onPointerDown(PointerDownEvent event) {
    _pointersChanged(1);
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
    _pointersChanged(-1);
    _tapOrigin = null;
    _tapPointer = null;
    if (wasTap && _doubleTap.register(position)) {
      unawaited(_fit(animate: true));
      return;
    }
    if (wasTap) {
      unawaited(_handleTap(position));
    }
  }

  void _onPointerCancel(PointerCancelEvent event) {
    _tapOrigin = null;
    _tapPointer = null;
    _pointersChanged(-1);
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
    if (map != null) unawaited(map.setGestureInProgress(false));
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
    if (mounted) setState(() => _releasedViewport = true);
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
    await _fit();
  }

  Future<void> _onStyleLoaded() async {
    final map = _map;
    if (map == null || !mounted) return;
    await MapboxBasemapConfig.apply(
      map,
      brightness: Theme.of(context).brightness,
      showPlaceLabels: true,
    );
    await WaypointMapStyle.ensureImages(map);
    await _ensureSources(map);
    _ready = true;
    await _paint();
    await _fit();
    if (mounted) setState(() => _cameraReady = true);
  }

  Future<void> _ensureSources(MapboxMap map) async {
    if (!await map.style.styleSourceExists(_lineSource)) {
      await map.style.addSource(
        GeoJsonSource(
          id: _lineSource,
          data: _empty,
          tolerance: RideLineStyle.geoJsonTolerance,
        ),
      );
    }
    if (!await map.style.styleSourceExists(_pointSource)) {
      await map.style.addSource(GeoJsonSource(id: _pointSource, data: _empty));
    }
    if (!await map.style.styleSourceExists(_cursorSource)) {
      await map.style.addSource(GeoJsonSource(id: _cursorSource, data: _empty));
    }
    final color = _lineColor(widget.routeColor);
    final line = LineLayer(
      id: _lineLayer,
      sourceId: _lineSource,
      slot: LayerSlot.TOP,
      lineColor: color.toARGB32(),
      lineOpacity: RideLineStyle.lineOpacity,
      lineWidth: RideLineStyle.selectedLineWidth,
      lineWidthUnit: LineWidthUnit.PIXELS,
      lineEmissiveStrength: 1,
      lineCap: LineCap.ROUND,
      lineJoin: LineJoin.ROUND,
      lineBorderWidth: RideLineStyle.selectedLineBorderWidth,
      lineBorderColor: RideLineStyle.borderColor.toARGB32(),
    );
    if (await map.style.styleLayerExists(_lineLayer)) {
      await map.style.updateLayer(line);
    } else {
      await map.style.addLayer(line);
    }
    final circles = WaypointMapStyle.circles(
      id: _circleLayer,
      sourceId: _pointSource,
      selectedColorHex: WaypointMapStyle.colorHex(color),
    );
    if (await map.style.styleLayerExists(_circleLayer)) {
      await map.style.updateLayer(circles);
    } else {
      await map.style.addLayer(circles);
    }
    final labels = SymbolLayer(
      id: _labelLayer,
      sourceId: _pointSource,
      slot: LayerSlot.TOP,
      filter: WaypointMapStyle.viaFilter,
      textFieldExpression: [
        'to-string',
        ['get', 'n'],
      ],
      textSize: 11,
      textColor: RideLineStyle.borderColor.toARGB32(),
      textAllowOverlap: true,
      textIgnorePlacement: true,
    );
    if (await map.style.styleLayerExists(_labelLayer)) {
      await map.style.updateLayer(labels);
    } else {
      await map.style.addLayer(labels);
    }
    await WaypointMapStyle.upsertIconLayer(
      map,
      id: _iconLayer,
      sourceId: _pointSource,
    );
    final cursor = CircleLayer(
      id: _cursorLayer,
      sourceId: _cursorSource,
      slot: LayerSlot.TOP,
      circleRadius: 7,
      circleColor: color.toARGB32(),
      circleStrokeWidth: 3,
      circleStrokeColor: RideLineStyle.borderColor.toARGB32(),
      circleEmissiveStrength: 1,
    );
    if (await map.style.styleLayerExists(_cursorLayer)) {
      await map.style.updateLayer(cursor);
    } else {
      await map.style.addLayer(cursor);
    }
  }

  Future<void> _paint() async {
    final map = _map;
    if (map == null || !_ready) return;
    await _setGeoJson(_lineSource, _lineGeoJson(widget.coordinates));
    await _setGeoJson(
      _pointSource,
      WaypointMapStyle.pointsGeoJson(
        widget.waypoints,
        selectedIndex: widget.selectedWaypoint,
        endsOnly: true,
      ),
    );
    await _paintCursor();
  }

  Future<void> _paintCursor() async {
    if (!_ready) return;
    await _setGeoJson(
      _cursorSource,
      RouteAlong.pointGeoJson(widget.cursor?.lngLat),
    );
  }

  Future<void> _handleTap(Offset local) async {
    final index = await _waypointHit(local);
    if (!mounted) return;
    if (index != null) {
      widget.onWaypointTap?.call(index);
      return;
    }
    await _handleRouteTap(local);
  }

  Future<int?> _waypointHit(Offset local) async {
    final map = _map;
    if (map == null || widget.waypoints.isEmpty) return null;
    try {
      const radius = MapDoubleTap.slop;
      final hits = await map.queryRenderedFeatures(
        RenderedQueryGeometry.fromScreenBox(
          ScreenBox(
            min: ScreenCoordinate(x: local.dx - radius, y: local.dy - radius),
            max: ScreenCoordinate(x: local.dx + radius, y: local.dy + radius),
          ),
        ),
        RenderedQueryOptions(layerIds: [_circleLayer], filter: null),
      );
      for (final hit in hits) {
        final feature = hit?.queriedFeature.feature;
        final props = feature?['properties'];
        if (props is! Map) continue;
        final index = waypointIndexFromProperties(props);
        if (index != null && index >= 0 && index < widget.waypoints.length) {
          return index;
        }
      }
    } catch (_) {}
    return null;
  }

  Future<void> _handleRouteTap(Offset local) async {
    final map = _map;
    final onTap = widget.onRouteTap;
    if (map == null || onTap == null) return;
    try {
      const radius = MapDoubleTap.slop;
      final hits = await map.queryRenderedFeatures(
        RenderedQueryGeometry.fromScreenBox(
          ScreenBox(
            min: ScreenCoordinate(x: local.dx - radius, y: local.dy - radius),
            max: ScreenCoordinate(x: local.dx + radius, y: local.dy + radius),
          ),
        ),
        RenderedQueryOptions(layerIds: [_lineLayer], filter: null),
      );
      if (hits.isEmpty) return;
    } catch (_) {
      return;
    }
    final geo = await _lngLatFor(local);
    if (geo == null) return;
    onTap(lng: geo.lng, lat: geo.lat);
  }

  Future<({double lng, double lat})?> _lngLatFor(Offset local) async {
    final map = _map;
    final size = context.size;
    if (map == null || size == null || size.width < 2) return null;
    try {
      final camera = await map.getCameraState();
      return StoryMapTwoFingerCamera.screenToLngLat(
        screen: local,
        centerLng: camera.center.coordinates.lng.toDouble(),
        centerLat: camera.center.coordinates.lat.toDouble(),
        zoom: camera.zoom,
        width: size.width,
        height: size.height,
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

  List<Widget> _cursorOverlays(double width, double height) {
    return RouteCursorReadout.onMap(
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
    );
  }

  Future<void> _fit({bool animate = false}) async {
    final map = _map;
    final bounds = _bounds();
    final size = context.size;
    if (map == null || bounds == null || size == null || size.width < 2) return;
    final camera = StoryMapTwoFingerCamera.fit(
      minLng: bounds.minLng,
      minLat: bounds.minLat,
      maxLng: bounds.maxLng,
      maxLat: bounds.maxLat,
      width: size.width,
      height: size.height,
    );
    final options = CameraOptions(
      center: Point(coordinates: Position(camera.lng, camera.lat)),
      zoom: camera.zoom,
      bearing: 0,
      pitch: 0,
    );
    try {
      if (animate) {
        await map.flyTo(options, MapAnimationOptions(duration: 550));
      } else {
        await map.setCamera(options);
      }
      _rememberCamera(lng: camera.lng, lat: camera.lat, zoom: camera.zoom);
    } catch (_) {}
  }

  Future<void> _setGeoJson(String sourceId, String data) async {
    final map = _map;
    if (map == null) return;
    try {
      final source = await map.style.getSource(sourceId);
      if (source is GeoJsonSource) await source.updateGeoJSON(data);
    } catch (_) {}
  }

  static String _lineGeoJson(List<List<double>> coordinates) {
    if (coordinates.length < 2) return _empty;
    return jsonEncode({
      'type': 'FeatureCollection',
      'features': [
        {
          'type': 'Feature',
          'properties': {},
          'geometry': {'type': 'LineString', 'coordinates': coordinates},
        },
      ],
    });
  }
}

class _Bounds {
  const _Bounds({
    required this.minLat,
    required this.maxLat,
    required this.minLng,
    required this.maxLng,
  });

  final double minLat;
  final double maxLat;
  final double minLng;
  final double maxLng;
}

double mathMin(double a, double b) => a < b ? a : b;
double mathMax(double a, double b) => a > b ? a : b;

Color _lineColor(String? hex) => RideLineStyle.parse(hex);
