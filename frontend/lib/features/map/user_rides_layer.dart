import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart';

import '../../shared/services/activity_api_service.dart';
import '../../shared/services/auth_service.dart';
import '../rides/rides_filter_store.dart';
import 'map_ride_info.dart';
import 'ride_geojson_cache.dart';
import 'ride_line_style.dart';

const _sourceId = 'user-rides';
const _layerId = 'user-rides-line';
const _selectedLayerId = 'user-rides-line-selected';
const _emptyGeoJson = '{"type":"FeatureCollection","features":[]}';
const _rideTapId = 'user-rides-tap';
const _selectedTapId = 'user-rides-selected-tap';
const _mapTapId = 'user-rides-map-tap';

const _lineWidth = RideLineStyle.lineWidth;
const _selectedLineWidth = RideLineStyle.selectedLineWidth;

class UserRidesLayer {
  UserRidesLayer({ActivityApiService? api, this.onSelectionChanged})
    : _api = api ?? ActivityApiService();

  final ActivityApiService _api;
  final ValueChanged<MapRideInfo?>? onSelectionChanged;
  MapboxMap? _map;
  bool _ready = false;
  bool _fetching = false;
  Timer? _debounce;
  String? _selectedId;
  bool _pendingFull = false;
  bool _queuedFull = false;
  bool _queuedMerge = false;
  int _appliedGeneration = -1;
  final RideGeoJsonCache _cache = RideGeoJsonCache();

  Future<void> attach(MapboxMap map) async {
    _map = map;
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
        width: _lineWidth,
        opacity: 0.92,
      );
      await _upsertLineLayer(
        map,
        id: _selectedLayerId,
        width: _selectedLineWidth,
        opacity: 1,
        filter: _idFilter(_selectedId),
      );
      _bindTaps(map);
      _ready = true;
      await refresh();
    } catch (_) {
      _ready = false;
    }
  }

  static Future<void> _upsertLineLayer(
    MapboxMap map, {
    required String id,
    required double width,
    required double opacity,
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
      // Tile pixels scaled by latitude so globe un-projection stays even.
      lineWidthUnit: LineWidthUnit.PIXELS,
      lineEmissiveStrength: 1,
      lineElevationReference: LineElevationReference.NONE,
      lineCap: LineCap.ROUND,
      lineJoin: LineJoin.ROUND,
      lineBorderWidthExpression: RideLineStyle.scaledWidth(
        id == _selectedLayerId ? 1.4 : 0.8,
      ),
      lineBorderColor: RideLineStyle.borderColor.toARGB32(),
    );
    final hasLayer = await map.style.styleLayerExists(id);
    if (hasLayer) {
      await map.style.updateLayer(layer);
    } else {
      await map.style.addLayer(layer);
    }
  }

  void _bindTaps(MapboxMap map) {
    map.removeInteraction(_rideTapId);
    map.removeInteraction(_selectedTapId);
    map.removeInteraction(_mapTapId);
    map.addInteraction(
      TapInteraction(
        FeaturesetDescriptor(layerId: _layerId),
        _onFeatureTap,
        radius: 24,
      ),
      interactionID: _rideTapId,
    );
    map.addInteraction(
      TapInteraction(
        FeaturesetDescriptor(layerId: _selectedLayerId),
        _onFeatureTap,
        radius: 24,
      ),
      interactionID: _selectedTapId,
    );
    map.addInteraction(
      TapInteraction.onMap((_) => unawaited(clearSelection())),
      interactionID: _mapTapId,
    );
  }

  void _onFeatureTap(
    TypedFeaturesetFeature<FeaturesetDescriptor> feature,
    MapContentGestureContext _,
  ) {
    final ride = MapRideInfo.fromProperties(feature.properties);
    if (ride.id.isEmpty) return;
    unawaited(_select(ride));
  }

  Future<void> _select(MapRideInfo ride) async {
    _selectedId = ride.id;
    await _applySelectedFilter();
    onSelectionChanged?.call(ride);
  }

  Future<void> selectRide(MapRideInfo ride) => _select(ride);

  List<List<double>>? lineCoordinates(String id) {
    final feature = _cache.featureById(id);
    if (feature == null) return null;
    final geometry = feature['geometry'];
    if (geometry is! Map) return null;
    final coords = geometry['coordinates'];
    if (coords is! List) return null;
    final points = <List<double>>[];
    for (final raw in coords) {
      if (raw is! List || raw.length < 2) continue;
      final lng = raw[0];
      final lat = raw[1];
      if (lng is num && lat is num) {
        points.add([lng.toDouble(), lat.toDouble()]);
      }
    }
    return points.isEmpty ? null : points;
  }

  String? routeColor(String id) {
    final feature = _cache.featureById(id);
    final props = feature?['properties'];
    if (props is! Map) return null;
    final color = props['route_color'];
    if (color is String && color.trim().isNotEmpty) return color.trim();
    return null;
  }

  Future<void> clearSelection() async {
    if (_selectedId == null) {
      onSelectionChanged?.call(null);
      return;
    }
    _selectedId = null;
    await _applySelectedFilter();
    onSelectionChanged?.call(null);
  }

  Future<void> _applySelectedFilter() async {
    final map = _map;
    if (map == null) return;
    try {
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

  void scheduleRefresh({bool merge = false}) {
    if (!merge) _pendingFull = true;
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 1000), () {
      final full = _pendingFull;
      _pendingFull = false;
      refresh(merge: !full);
    });
  }

  Future<void> refresh({bool merge = false}) async {
    final map = _map;
    if (map == null || !_ready) return;
    if (_fetching) {
      if (merge) {
        _queuedMerge = true;
      } else {
        _queuedFull = true;
      }
      return;
    }
    if (!AuthService.isLoggedIn || AuthService.accessToken == null) {
      await clear();
      return;
    }
    _fetching = true;
    try {
      await RidesFilterStore.instance.ensureLoaded();
      final store = RidesFilterStore.instance;
      final generation = store.generation;
      final filters = store.filter.toQueryParameters();
      final incremental =
          merge &&
          generation == _appliedGeneration &&
          !_cache.isEmpty &&
          _cache.latestCreatedAt != null;
      final geo = await _api.mapGeoJson(
        after: incremental ? _cache.latestCreatedAt : null,
        filters: filters,
      );
      final features = geo['features'];
      if (!incremental) {
        _cache.replace(features is List ? features : const []);
      } else if (features is List && features.isNotEmpty) {
        _cache.merge(features);
      }
      _appliedGeneration = generation;
      await _setGeoJson(jsonEncode(_cache.toGeoJson()));
      await _applySelectedFilter();
    } catch (_) {
      // Map overlay is best-effort; keep the last successful draw.
    } finally {
      _fetching = false;
      final replayFull = _queuedFull;
      final replayMerge = _queuedMerge;
      _queuedFull = false;
      _queuedMerge = false;
      if (replayFull || replayMerge) {
        unawaited(refresh(merge: !replayFull));
      }
    }
  }

  Future<void> clear() async {
    _debounce?.cancel();
    _pendingFull = false;
    _queuedFull = false;
    _queuedMerge = false;
    _appliedGeneration = -1;
    _cache.clear();
    await clearSelection();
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
    final map = _map;
    if (map != null) {
      map.removeInteraction(_rideTapId);
      map.removeInteraction(_selectedTapId);
      map.removeInteraction(_mapTapId);
    }
    _map = null;
    _ready = false;
  }
}
