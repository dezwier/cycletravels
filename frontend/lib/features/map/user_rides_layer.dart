import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart';

import '../rides/ride_catalog_store.dart';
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
  UserRidesLayer({RideCatalogStore? catalog, this.onSelectionChanged})
    : _catalog = catalog ?? RideCatalogStore.instance;

  final RideCatalogStore _catalog;
  final ValueChanged<MapRideInfo?>? onSelectionChanged;
  MapboxMap? _map;
  bool _ready = false;
  bool _selectionEnabled = true;
  bool _visible = true;
  String? _selectedId;
  int _paintSeq = 0;

  RideGeoJsonCache get _cache => _catalog.mapCache;

  Future<void> attach(MapboxMap map) async {
    _map = map;
    try {
      final hasSource = await map.style.styleSourceExists(_sourceId);
      if (!hasSource) {
        await map.style.addSource(
          GeoJsonSource(
            id: _sourceId,
            data: _emptyGeoJson,
            tolerance: RideLineStyle.geoJsonTolerance,
          ),
        );
      } else {
        try {
          await map.style.setStyleSourceProperty(
            _sourceId,
            'tolerance',
            RideLineStyle.geoJsonTolerance,
          );
        } catch (_) {}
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
      if (_selectionEnabled) {
        _bindTaps(map);
      }
      _ready = true;
      _catalog.addListener(_onCatalog);
      unawaited(_catalog.hydrate());
      await _paint();
      unawaited(_catalog.refreshMap(merge: !_cache.isEmpty));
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
      lineBorderWidth: id == _selectedLayerId
          ? RideLineStyle.selectedLineBorderWidth
          : RideLineStyle.lineBorderWidth,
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

  Future<void> setSelectionEnabled(bool enabled) async {
    _selectionEnabled = enabled;
    final map = _map;
    if (map == null) return;
    if (enabled) {
      _bindTaps(map);
      return;
    }
    map.removeInteraction(_rideTapId);
    map.removeInteraction(_selectedTapId);
    map.removeInteraction(_mapTapId);
    await clearSelection();
  }

  Future<void> setVisible(bool visible) async {
    _visible = visible;
    if (!_ready) return;
    await _paint();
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
    _catalog.scheduleRefresh(merge: merge);
  }

  Future<void> refresh({bool merge = false}) =>
      _catalog.refreshMap(merge: merge);

  void _onCatalog() => unawaited(_paint());

  Future<void> _paint() async {
    final seq = ++_paintSeq;
    if (!_ready) return;
    final data = (!_visible || _cache.isEmpty)
        ? _emptyGeoJson
        : jsonEncode(_cache.toGeoJson());
    if (seq != _paintSeq) return;
    await _setGeoJson(data, seq: seq);
    if (seq != _paintSeq) return;
    await _applySelectedFilter();
  }

  Future<void> clear() async {
    await clearSelection();
    final seq = ++_paintSeq;
    await _setGeoJson(_emptyGeoJson, seq: seq);
  }

  Future<void> _setGeoJson(String data, {required int seq}) async {
    final map = _map;
    if (map == null || seq != _paintSeq) return;
    try {
      final source = await map.style.getSource(_sourceId);
      if (seq != _paintSeq) return;
      if (source is GeoJsonSource) {
        await source.updateGeoJSON(data);
      }
    } catch (_) {}
  }

  void dispose() {
    _catalog.removeListener(_onCatalog);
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
