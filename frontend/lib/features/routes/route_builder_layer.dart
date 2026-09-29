import 'dart:async';
import 'dart:convert';

import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart';

import '../map/ride_line_style.dart';
import 'route_along.dart';
import 'route_builder_controller.dart';
import 'waypoint_insert.dart';
import 'waypoint_map_style.dart';

const _emptyGeoJson = '{"type":"FeatureCollection","features":[]}';
const _lineSourceId = 'route-builder-line';
const _pointSourceId = 'route-builder-points';
const _lineLayerId = 'route-builder-line-layer';
const circleLayerId = 'route-builder-circles';
const labelLayerId = 'route-builder-labels';
const iconLayerId = 'route-builder-waypoint-icons';
const _cursorSourceId = 'route-builder-cursor';
const _cursorLayerId = 'route-builder-cursor-layer';

class RouteBuilderLayer {
  MapboxMap? _map;
  bool _ready = false;
  int _writeGen = 0;
  int _cursorGen = 0;

  bool get isReady => _ready;

  Future<void> attach(MapboxMap map) async {
    _map = map;
    try {
      await _awaitStyle(map);
      await _ensureSource(map, _lineSourceId);
      await _ensureSource(map, _pointSourceId);
      await _ensureSource(map, _cursorSourceId);
      await _upsertLine(map);
      await _upsertCircles(map);
      await WaypointMapStyle.ensureImages(map);
      await _upsertLabels(map);
      await WaypointMapStyle.upsertIconLayer(
        map,
        id: iconLayerId,
        sourceId: _pointSourceId,
      );
      await _upsertCursor(map);
      _ready = true;
    } catch (_) {
      try {
        _ready =
            await map.style.styleSourceExists(_lineSourceId) &&
            await map.style.styleLayerExists(_lineLayerId);
      } catch (_) {
        _ready = false;
      }
    }
  }

  static Future<void> _awaitStyle(MapboxMap map) async {
    for (var i = 0; i < 6; i++) {
      try {
        if (await map.style.isStyleLoaded()) return;
      } catch (_) {}
      await Future<void>.delayed(Duration(milliseconds: 32 * (i + 1)));
    }
  }

  Future<void> paint(
    RouteBuilderController controller, {
    int? selectedIndex,
  }) async {
    if (!_ready) return;
    final gen = ++_writeGen;
    await _setGeoJson(
      _lineSourceId,
      _lineGeoJson(controller.coordinates),
      gen: gen,
      current: () => _writeGen,
    );
    if (gen != _writeGen) return;
    await _setGeoJson(
      _pointSourceId,
      WaypointMapStyle.pointsGeoJson(
        controller.waypoints,
        selectedIndex: selectedIndex,
        endsOnly: true,
      ),
      gen: gen,
      current: () => _writeGen,
    );
  }

  Future<void> paintCursor(RouteCursor? cursor) async {
    if (!_ready) return;
    final gen = ++_cursorGen;
    await _setGeoJson(
      _cursorSourceId,
      RouteAlong.pointGeoJson(cursor?.lngLat),
      gen: gen,
      current: () => _cursorGen,
    );
  }

  Future<void> paintLine(List<List<double>> coordinates) async {
    if (!_ready) return;
    final gen = ++_writeGen;
    await _setGeoJson(
      _lineSourceId,
      _lineGeoJson(coordinates),
      gen: gen,
      current: () => _writeGen,
    );
    if (gen != _writeGen) return;
    await _setGeoJson(
      _pointSourceId,
      _emptyGeoJson,
      gen: gen,
      current: () => _writeGen,
    );
  }

  Future<void> paintDetail({
    required List<List<List<double>>> lines,
    List<RouteWaypoint> waypoints = const [],
    int? selectedIndex,
    int? lineColor,
  }) async {
    if (!_ready) return;
    final gen = ++_writeGen;
    final map = _map;
    if (map != null && lineColor != null) {
      await _upsertLine(map, color: lineColor);
    }
    if (gen != _writeGen) return;
    await _setGeoJson(
      _lineSourceId,
      _linesGeoJson(lines),
      gen: gen,
      current: () => _writeGen,
    );
    if (gen != _writeGen) return;
    await _setGeoJson(
      _pointSourceId,
      WaypointMapStyle.pointsGeoJson(
        waypoints,
        selectedIndex: selectedIndex,
        endsOnly: true,
      ),
      gen: gen,
      current: () => _writeGen,
    );
  }

  Future<void> clear() async {
    final gen = ++_writeGen;
    final cursor = ++_cursorGen;
    await _setGeoJson(
      _lineSourceId,
      _emptyGeoJson,
      gen: gen,
      current: () => _writeGen,
    );
    if (gen != _writeGen) return;
    await _setGeoJson(
      _pointSourceId,
      _emptyGeoJson,
      gen: gen,
      current: () => _writeGen,
    );
    if (cursor != _cursorGen) return;
    await _setGeoJson(
      _cursorSourceId,
      _emptyGeoJson,
      gen: cursor,
      current: () => _cursorGen,
    );
  }

  Future<void> _ensureSource(MapboxMap map, String id) async {
    final hasSource = await map.style.styleSourceExists(id);
    if (!hasSource) {
      await map.style.addSource(
        GeoJsonSource(
          id: id,
          data: _emptyGeoJson,
          tolerance: RideLineStyle.geoJsonTolerance,
        ),
      );
    } else if (id == _lineSourceId) {
      try {
        await map.style.setStyleSourceProperty(
          id,
          'tolerance',
          RideLineStyle.geoJsonTolerance,
        );
      } catch (_) {}
    }
  }

  Future<void> _upsertLine(MapboxMap map, {int? color}) async {
    final layer = LineLayer(
      id: _lineLayerId,
      sourceId: _lineSourceId,
      slot: LayerSlot.TOP,
      lineColor: color ?? RideLineStyle.defaultColor.toARGB32(),
      lineOpacity: RideLineStyle.lineOpacity,
      lineWidth: RideLineStyle.selectedLineWidth,
      lineWidthUnit: LineWidthUnit.PIXELS,
      lineEmissiveStrength: 1,
      lineElevationReference: LineElevationReference.NONE,
      lineCap: LineCap.ROUND,
      lineJoin: LineJoin.ROUND,
      lineBorderWidth: RideLineStyle.selectedLineBorderWidth,
      lineBorderColor: RideLineStyle.borderColor.toARGB32(),
    );
    if (await map.style.styleLayerExists(_lineLayerId)) {
      await map.style.updateLayer(layer);
    } else {
      await map.style.addLayer(layer);
    }
  }

  Future<void> _upsertCircles(MapboxMap map) async {
    final layer = WaypointMapStyle.circles(
      id: circleLayerId,
      sourceId: _pointSourceId,
      selectedColorHex: RideLineStyle.defaultColorHex,
    );
    if (await map.style.styleLayerExists(circleLayerId)) {
      await map.style.updateLayer(layer);
    } else {
      await map.style.addLayer(layer);
    }
  }

  Future<void> _upsertLabels(MapboxMap map) async {
    final layer = SymbolLayer(
      id: labelLayerId,
      sourceId: _pointSourceId,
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
    if (await map.style.styleLayerExists(labelLayerId)) {
      await map.style.updateLayer(layer);
    } else {
      await map.style.addLayer(layer);
    }
  }

  Future<void> _upsertCursor(MapboxMap map) async {
    final layer = CircleLayer(
      id: _cursorLayerId,
      sourceId: _cursorSourceId,
      slot: LayerSlot.TOP,
      circleRadius: 7,
      circleColor: RideLineStyle.defaultColor.toARGB32(),
      circleStrokeWidth: 3,
      circleStrokeColor: RideLineStyle.borderColor.toARGB32(),
      circleEmissiveStrength: 1,
    );
    if (await map.style.styleLayerExists(_cursorLayerId)) {
      await map.style.updateLayer(layer);
    } else {
      await map.style.addLayer(layer);
    }
  }

  Future<void> _setGeoJson(
    String sourceId,
    String data, {
    required int gen,
    required int Function() current,
  }) async {
    final map = _map;
    if (map == null || gen != current()) return;
    try {
      final source = await map.style.getSource(sourceId);
      if (gen != current()) return;
      if (source is GeoJsonSource) {
        await source.updateGeoJSON(data);
      }
    } catch (_) {}
  }

  static String _lineGeoJson(List<List<double>> coordinates) {
    return _linesGeoJson([coordinates]);
  }

  static String _linesGeoJson(List<List<List<double>>> lines) {
    final features = [
      for (final line in lines)
        if (line.length >= 2)
          {
            'type': 'Feature',
            'properties': <String, Object>{},
            'geometry': {'type': 'LineString', 'coordinates': line},
          },
    ];
    if (features.isEmpty) return _emptyGeoJson;
    return jsonEncode({'type': 'FeatureCollection', 'features': features});
  }

  void dispose() {
    _map = null;
    _ready = false;
  }
}
