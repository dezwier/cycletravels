import 'dart:async';
import 'dart:convert';

import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart';

import '../../core/themes/app_theme.dart';
import '../../shared/services/activity_api_service.dart';
import '../../shared/services/auth_service.dart';

const _sourceId = 'user-rides';
const _layerId = 'user-rides-line';
const _emptyGeoJson = '{"type":"FeatureCollection","features":[]}';

class UserRidesLayer {
  UserRidesLayer({ActivityApiService? api}) : _api = api ?? ActivityApiService();

  final ActivityApiService _api;
  MapboxMap? _map;
  bool _ready = false;
  bool _fetching = false;
  Timer? _debounce;

  Future<void> attach(MapboxMap map) async {
    _map = map;
    try {
      final hasSource = await map.style.styleSourceExists(_sourceId);
      if (!hasSource) {
        await map.style.addSource(GeoJsonSource(id: _sourceId, data: _emptyGeoJson));
      }
      final hasLayer = await map.style.styleLayerExists(_layerId);
      if (!hasLayer) {
        await map.style.addLayer(
          LineLayer(
            id: _layerId,
            sourceId: _sourceId,
            lineColor: AppTheme.darkGreen.toARGB32(),
            lineOpacity: 0.5,
            lineWidth: 2.4,
            lineCap: LineCap.ROUND,
            lineJoin: LineJoin.ROUND,
          ),
        );
      }
      _ready = true;
      await refresh();
    } catch (_) {
      _ready = false;
    }
  }

  void scheduleRefresh() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), refresh);
  }

  Future<void> refresh() async {
    final map = _map;
    if (map == null || !_ready || _fetching) return;
    if (!AuthService.isLoggedIn || AuthService.accessToken == null) {
      await _setGeoJson(_emptyGeoJson);
      return;
    }
    _fetching = true;
    try {
      final state = await map.getCameraState();
      final bounds = await map.coordinateBoundsForCamera(
        CameraOptions(
          center: state.center,
          zoom: state.zoom,
          bearing: state.bearing,
          pitch: state.pitch,
          padding: state.padding,
        ),
      );
      final west = bounds.southwest.coordinates.lng.toDouble();
      final south = bounds.southwest.coordinates.lat.toDouble();
      final east = bounds.northeast.coordinates.lng.toDouble();
      final north = bounds.northeast.coordinates.lat.toDouble();
      final geo = await _api.mapGeoJson(
        west: west,
        south: south,
        east: east,
        north: north,
        zoom: state.zoom,
      );
      await _setGeoJson(jsonEncode(geo));
    } catch (_) {
      // Map overlay is best-effort; keep the last successful draw.
    } finally {
      _fetching = false;
    }
  }

  Future<void> clear() async {
    await _setGeoJson(_emptyGeoJson);
  }

  Future<void> _setGeoJson(String data) async {
    final map = _map;
    if (map == null) return;
    try {
      final source = await map.style.getSource(_sourceId);
      if (source is GeoJsonSource) {
        await source.updateGeoJSON(data);
      }
    } catch (_) {}
  }

  void dispose() {
    _debounce?.cancel();
    _map = null;
    _ready = false;
  }
}
