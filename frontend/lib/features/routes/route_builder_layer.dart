import 'dart:convert';

import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart';

import '../map/ride_line_style.dart';
import 'route_builder_controller.dart';
import 'waypoint_insert.dart';

const _emptyGeoJson = '{"type":"FeatureCollection","features":[]}';
const _lineSourceId = 'route-builder-line';
const _pointSourceId = 'route-builder-points';
const _lineLayerId = 'route-builder-line-layer';
const circleLayerId = 'route-builder-circles';
const labelLayerId = 'route-builder-labels';

class RouteBuilderLayer {
  MapboxMap? _map;
  bool _ready = false;

  Future<void> attach(MapboxMap map) async {
    _map = map;
    try {
      await _ensureSource(map, _lineSourceId);
      await _ensureSource(map, _pointSourceId);
      await _upsertLine(map);
      await _upsertCircles(map);
      await _upsertLabels(map);
      _ready = true;
    } catch (_) {
      _ready = false;
    }
  }

  Future<void> paint(RouteBuilderController controller) async {
    if (!_ready) return;
    await _setGeoJson(_lineSourceId, _lineGeoJson(controller.coordinates));
    await _setGeoJson(_pointSourceId, _pointsGeoJson(controller.waypoints));
  }

  Future<void> paintLine(List<List<double>> coordinates) async {
    if (!_ready) return;
    await _setGeoJson(_lineSourceId, _lineGeoJson(coordinates));
    await _setGeoJson(_pointSourceId, _emptyGeoJson);
  }

  Future<void> clear() async {
    await _setGeoJson(_lineSourceId, _emptyGeoJson);
    await _setGeoJson(_pointSourceId, _emptyGeoJson);
  }

  Future<void> _ensureSource(MapboxMap map, String id) async {
    final hasSource = await map.style.styleSourceExists(id);
    if (!hasSource) {
      await map.style.addSource(GeoJsonSource(id: id, data: _emptyGeoJson));
    }
  }

  Future<void> _upsertLine(MapboxMap map) async {
    final layer = LineLayer(
      id: _lineLayerId,
      sourceId: _lineSourceId,
      slot: LayerSlot.TOP,
      lineColor: RideLineStyle.defaultColor.toARGB32(),
      lineOpacity: RideLineStyle.lineOpacity,
      lineWidth: RideLineStyle.selectedLineWidth,
      lineWidthUnit: LineWidthUnit.PIXELS,
      lineEmissiveStrength: 1,
      lineElevationReference: LineElevationReference.NONE,
      lineCap: LineCap.ROUND,
      lineJoin: LineJoin.ROUND,
      lineBorderWidth: 1.2,
      lineBorderColor: RideLineStyle.borderColor.toARGB32(),
    );
    if (await map.style.styleLayerExists(_lineLayerId)) {
      await map.style.updateLayer(layer);
    } else {
      await map.style.addLayer(layer);
    }
  }

  Future<void> _upsertCircles(MapboxMap map) async {
    final layer = CircleLayer(
      id: circleLayerId,
      sourceId: _pointSourceId,
      slot: LayerSlot.TOP,
      circleRadius: 11,
      circleColor: RideLineStyle.defaultColor.toARGB32(),
      circleStrokeWidth: 2,
      circleStrokeColor: RideLineStyle.borderColor.toARGB32(),
      circleEmissiveStrength: 1,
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

  Future<void> _setGeoJson(String sourceId, String data) async {
    final map = _map;
    if (map == null) return;
    try {
      final source = await map.style.getSource(sourceId);
      if (source is GeoJsonSource) {
        await source.updateGeoJSON(data);
      }
    } catch (_) {}
  }

  static String _lineGeoJson(List<List<double>> coordinates) {
    if (coordinates.length < 2) return _emptyGeoJson;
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

  static String _pointsGeoJson(List<RouteWaypoint> waypoints) {
    if (waypoints.isEmpty) return _emptyGeoJson;
    return jsonEncode({
      'type': 'FeatureCollection',
      'features': [
        for (var i = 0; i < waypoints.length; i++)
          {
            'type': 'Feature',
            'properties': {'i': i, 'n': i + 1},
            'geometry': {
              'type': 'Point',
              'coordinates': waypoints[i].lngLat,
            },
          },
      ],
    });
  }

  void dispose() {
    _map = null;
    _ready = false;
  }
}
