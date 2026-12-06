import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart';

import '../../../core/config/map_config.dart';
import '../../../core/config/mapbox_basemap_config.dart';
import '../../../core/themes/app_theme.dart';
import '../../../shared/widgets/pulse_placeholder.dart';
import '../../map/two_finger_camera.dart';
import '../../map/two_finger_map.dart';
import '../../stories/story_hero_layout.dart';
import '../exploration_stats.dart';

enum WorldMapMode { countries, cells }

/// Opening frame for the world cards. South stops at the tip of South
/// America so Mercator does not inflate Antarctica across the card.
class WorldMapFrame {
  WorldMapFrame._();

  static const south = -58.0;
  static const north = 80.0;
  static const west = -180.0;
  static const east = 180.0;
  static const maxZoom = 14.0;
  static const minZoomFloor = -2.0;

  static double get heightOverWidth => StoryHeroLayout.mercatorAspect(
    minLng: west,
    minLat: south,
    maxLng: east,
    maxLat: north,
  );
}

/// Mapbox Standard world card. One finger scrolls the sheet; two fingers pan
/// and zoom.
class WorldOverviewMap extends StatefulWidget {
  const WorldOverviewMap({
    super.key,
    required this.mode,
    required this.visitedCodes,
    required this.cells,
  });

  final WorldMapMode mode;
  final List<String> visitedCodes;
  final List<List<int>> cells;

  @override
  State<WorldOverviewMap> createState() => _WorldOverviewMapState();
}

class _WorldOverviewMapState extends State<WorldOverviewMap>
    with TwoFingerCameraState<WorldOverviewMap> {
  static const _sourceId = 'ridden';
  static const _pointSourceId = 'ridden-points';
  static const _fillId = 'ridden-fill';
  static const _circleId = 'ridden-circles';
  static const _empty = '{"type":"FeatureCollection","features":[]}';

  MapboxMap? _map;
  bool _cameraReady = false;
  bool _styleApplied = false;
  bool _settingUp = false;
  bool _stylePending = false;
  ViewportState? _initialViewport;
  double _minZoom = 0;

  @override
  void didUpdateWidget(covariant WorldOverviewMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.mode != widget.mode ||
        oldWidget.visitedCodes != widget.visitedCodes ||
        oldWidget.cells != widget.cells) {
      unawaited(_pushOverlay());
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!MapConfig.hasMapboxAccessToken) {
      return const PulsePlaceholder.map(
        borderRadius: BorderRadius.all(Radius.circular(4)),
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final height = constraints.maxHeight;
        final viewport = _viewportFor(width, height);
        return ClipRRect(
          borderRadius: const BorderRadius.all(Radius.circular(4)),
          child: RawGestureDetector(
            gestures: {
              TwoFingerMapGestureRecognizer:
                  GestureRecognizerFactoryWithHandlers<
                    TwoFingerMapGestureRecognizer
                  >(() => TwoFingerMapGestureRecognizer(), (instance) {
                    instance
                      ..onStart = onTwoFingerStart
                      ..onUpdate = onTwoFingerUpdate
                      ..onEnd = onTwoFingerEnd;
                  }),
            },
            child: Stack(
              fit: StackFit.expand,
              children: [
                MapWidget(
                  key: ValueKey('world-${widget.mode.name}'),
                  styleUri: MapboxStyles.STANDARD,
                  viewport: _cameraReady ? const IdleViewportState() : viewport,
                  onMapCreated: _onMapCreated,
                  onStyleLoadedListener: (_) => unawaited(_onStyleLoaded()),
                ),
                if (!_cameraReady)
                  const PulsePlaceholder.map(
                    borderRadius: BorderRadius.all(Radius.circular(4)),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  ViewportState _viewportFor(double width, double height) {
    if (width <= 0 || height <= 0) {
      return _initialViewport ?? const IdleViewportState();
    }
    final fitted = _fit(width, height);
    _minZoom = fitted.zoom;
    _initialViewport ??= CameraViewportState(
      center: Point(coordinates: Position(fitted.lng, fitted.lat)),
      zoom: fitted.zoom,
      bearing: 0,
      pitch: 0,
    );
    return _initialViewport!;
  }

  ({double lng, double lat, double zoom}) _fit(double width, double height) {
    return StoryMapTwoFingerCamera.fit(
      minLng: WorldMapFrame.west,
      minLat: WorldMapFrame.south,
      maxLng: WorldMapFrame.east,
      maxLat: WorldMapFrame.north,
      width: width,
      height: height,
      inset: 0,
      minZoom: WorldMapFrame.minZoomFloor,
      maxZoom: WorldMapFrame.maxZoom,
    );
  }

  Future<void> _onMapCreated(MapboxMap map) async {
    _map = map;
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
  }

  Future<void> _onStyleLoaded() async {
    final map = _map;
    if (map == null || !mounted) {
      _stylePending = true;
      return;
    }
    if (_settingUp) return;
    _settingUp = true;
    try {
      await _installStyle(map);
      _styleApplied = true;
      _stylePending = false;
      await _pushOverlay();
    } catch (_) {
    } finally {
      _settingUp = false;
    }
    if (!mounted) return;
    setState(() => _cameraReady = true);
  }

  Future<void> _installStyle(MapboxMap map) async {
    final size = context.size;
    final width = size?.width ?? twoFingerSize.width;
    final height = size?.height ?? twoFingerSize.height;
    final fitted = width > 0 && height > 0
        ? _fit(width, height)
        : (lng: 0.0, lat: 20.0, zoom: 0.0);
    _minZoom = fitted.zoom;
    try {
      await map.style.setStyleImportConfigProperties(
        MapboxBasemapConfig.importId,
        MapboxBasemapConfig.styleConfig(
          brightness: Theme.of(context).brightness,
          showPlaceLabels: false,
          showMapLabels: false,
        ),
      );
    } catch (_) {}
    try {
      await map.style.setProjection(
        StyleProjection(name: StyleProjectionName.mercator),
      );
    } catch (_) {}
    try {
      await map.setCamera(
        CameraOptions(
          center: Point(coordinates: Position(fitted.lng, fitted.lat)),
          zoom: fitted.zoom,
          bearing: 0,
          pitch: 0,
        ),
      );
    } catch (_) {}
    try {
      await map.setBounds(
        CameraBoundsOptions(
          bounds: CoordinateBounds(
            southwest: Point(
              coordinates: Position(WorldMapFrame.west, WorldMapFrame.south),
            ),
            northeast: Point(
              coordinates: Position(WorldMapFrame.east, WorldMapFrame.north),
            ),
            infiniteBounds: false,
          ),
          minZoom: fitted.zoom,
          maxZoom: WorldMapFrame.maxZoom,
          minPitch: 0,
          maxPitch: 0,
        ),
      );
    } catch (_) {}
    if (!await map.style.styleSourceExists(_sourceId)) {
      await map.style.addSource(GeoJsonSource(id: _sourceId, data: _empty));
    }
    await _upsertFill(map);
    if (widget.mode == WorldMapMode.cells) {
      if (!await map.style.styleSourceExists(_pointSourceId)) {
        await map.style.addSource(
          GeoJsonSource(id: _pointSourceId, data: _empty),
        );
      }
      await _upsertCircles(map);
    }
  }

  Future<void> _upsertFill(MapboxMap map) async {
    final green = AppTheme.darkGreen.toARGB32();
    final layer = FillLayer(
      id: _fillId,
      sourceId: _sourceId,
      slot: LayerSlot.TOP,
      fillColor: green,
      fillOpacity: 0.9,
      fillEmissiveStrength: 1.0,
      minZoom: widget.mode == WorldMapMode.cells ? 5 : null,
    );
    if (await map.style.styleLayerExists(_fillId)) {
      await map.style.updateLayer(layer);
    } else {
      await map.style.addLayer(layer);
    }
  }

  Future<void> _upsertCircles(MapboxMap map) async {
    final green = AppTheme.darkGreen.toARGB32();
    final layer = CircleLayer(
      id: _circleId,
      sourceId: _pointSourceId,
      slot: LayerSlot.TOP,
      maxZoom: 8,
      circleRadiusExpression: const [
        'interpolate',
        ['linear'],
        ['zoom'],
        0,
        4.0,
        4,
        5.5,
        7,
        7.0,
      ],
      circleColor: green,
      circleEmissiveStrength: 1.0,
    );
    if (await map.style.styleLayerExists(_circleId)) {
      await map.style.updateLayer(layer);
    } else {
      await map.style.addLayer(layer);
    }
  }

  Future<void> _pushOverlay() async {
    final map = _map;
    if (map == null || !_styleApplied) return;
    final data = widget.mode == WorldMapMode.countries
        ? await _countriesGeoJson()
        : _cellsGeoJson();
    if (!mounted) return;
    await _setGeoJson(_sourceId, data);
    if (widget.mode == WorldMapMode.cells) {
      await _setGeoJson(_pointSourceId, _cellPointsGeoJson());
    }
  }

  Future<void> _setGeoJson(String sourceId, String data) async {
    final map = _map;
    if (map == null) return;
    try {
      final source = await map.style.getSource(sourceId);
      if (source is GeoJsonSource) await source.updateGeoJSON(data);
    } catch (_) {}
  }

  Future<String> _countriesGeoJson() async {
    final codes = widget.visitedCodes.toSet();
    if (codes.isEmpty) return _empty;
    try {
      final raw = await rootBundle.loadString('assets/geo/countries.geojson');
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return _empty;
      final features = decoded['features'];
      if (features is! List) return _empty;
      final kept = [
        for (final feature in features)
          if (feature is Map &&
              codes.contains('${(feature['properties'] as Map?)?['iso_a2']}'))
            feature,
      ];
      return jsonEncode({'type': 'FeatureCollection', 'features': kept});
    } catch (_) {
      return _empty;
    }
  }

  String _cellsGeoJson() {
    final features = <Map<String, dynamic>>[];
    for (final cell in widget.cells) {
      if (cell.length < 2) continue;
      final ring = kmCellRing(cell[0], cell[1]);
      features.add({
        'type': 'Feature',
        'properties': const <String, dynamic>{},
        'geometry': {
          'type': 'Polygon',
          'coordinates': [ring],
        },
      });
    }
    return jsonEncode({'type': 'FeatureCollection', 'features': features});
  }

  String _cellPointsGeoJson() {
    final features = <Map<String, dynamic>>[];
    for (final cell in widget.cells) {
      if (cell.length < 2) continue;
      features.add({
        'type': 'Feature',
        'properties': const <String, dynamic>{},
        'geometry': {
          'type': 'Point',
          'coordinates': [
            kmCellCenterLng(cell[0], cell[1]),
            kmCellCenterLat(cell[0]),
          ],
        },
      });
    }
    return jsonEncode({'type': 'FeatureCollection', 'features': features});
  }

  @override
  MapboxMap? get cameraMap => _map;

  @override
  double get twoFingerMinZoom => _minZoom;

  @override
  double get twoFingerMaxZoom => WorldMapFrame.maxZoom;

  /// Keep the world inside the frame vertically.
  @override
  ({double lng, double lat}) frameTwoFingerCenter({
    required double lng,
    required double lat,
    required double zoom,
  }) {
    var nextLat = lat;
    final width = twoFingerSize.width;
    final height = twoFingerSize.height;
    for (var i = 0; i < 3; i++) {
      final bottom = StoryMapTwoFingerCamera.screenToLngLat(
        screen: Offset(width / 2, height),
        centerLng: lng,
        centerLat: nextLat,
        zoom: zoom,
        width: width,
        height: height,
      );
      final top = StoryMapTwoFingerCamera.screenToLngLat(
        screen: Offset(width / 2, 0),
        centerLng: lng,
        centerLat: nextLat,
        zoom: zoom,
        width: width,
        height: height,
      );
      if (bottom.lat < WorldMapFrame.south) {
        nextLat += WorldMapFrame.south - bottom.lat;
      } else if (top.lat > WorldMapFrame.north) {
        nextLat -= top.lat - WorldMapFrame.north;
      } else {
        break;
      }
    }
    return (lng: lng, lat: nextLat);
  }

}

/// Closed ring for one kilometre cell, `[lng, lat]` corners.
List<List<double>> kmCellRing(int latIndex, int lngIndex) {
  final south = latIndex * kmLatStep;
  final north = (latIndex + 1) * kmLatStep;
  final step = kmLngStep(kmCellCenterLat(latIndex));
  final west = lngIndex * step;
  final east = (lngIndex + 1) * step;
  return [
    [west, south],
    [east, south],
    [east, north],
    [west, north],
    [west, south],
  ];
}
