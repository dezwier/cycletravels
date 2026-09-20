import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart';

import '../../core/config/map_config.dart';
import '../../core/config/mapbox_basemap_config.dart';
import '../../shared/services/story_api_service.dart';
import '../map/ride_geojson_cache.dart';
import '../map/ride_line_style.dart';

class StoryRouteMap extends StatefulWidget {
  const StoryRouteMap({
    super.key,
    required this.storyId,
    this.routeColor,
    this.height = 180,
    this.onInteracting,
    this.borderRadius = 8,
  });

  final String storyId;
  final String? routeColor;
  final double height;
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
    final mapChild =
        !MapConfig.hasMapboxAccessToken || (!_loading && !_hasFeatures)
        ? _placeholder(context)
        : (_loading && !_hasFeatures)
        ? _placeholder(context, loading: true)
        : MapWidget(
            key: ValueKey('story-map-${widget.storyId}'),
            styleUri: MapboxStyles.STANDARD,
            gestureRecognizers: {
              Factory<ScaleGestureRecognizer>(() => ScaleGestureRecognizer()),
              Factory<_TwoFingerEagerGestureRecognizer>(
                () => _TwoFingerEagerGestureRecognizer(),
              ),
            },
            onMapCreated: _onMapCreated,
            onStyleLoadedListener: (_) => unawaited(_onStyleLoaded()),
          );
    return ClipRRect(
      borderRadius: BorderRadius.circular(widget.borderRadius),
      child: SizedBox(
        height: widget.height,
        width: double.infinity,
        child: Listener(
          onPointerDown: (_) => _handlePointerChange(1),
          onPointerUp: (_) => _handlePointerChange(-1),
          onPointerCancel: (_) => _handlePointerChange(-1),
          child: mapChild,
        ),
      ),
    );
  }

  void _handlePointerChange(int delta) {
    _pointers = (_pointers + delta).clamp(0, 8).toInt();
    widget.onInteracting?.call(_pointers >= 2);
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
          pinchToZoomEnabled: true,
          pinchPanEnabled: true,
          doubleTapToZoomInEnabled: true,
          doubleTouchToZoomOutEnabled: true,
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
    final points = <Point>[];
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
          points.add(
            Point(coordinates: Position(lng.toDouble(), lat.toDouble())),
          );
        }
      }
    }
    if (points.isEmpty) return;
    try {
      final camera = await map.cameraForCoordinatesPadding(
        points,
        CameraOptions(bearing: 0, pitch: 0),
        MbxEdgeInsets(top: 28, left: 28, bottom: 28, right: 28),
        MapConfig.maxZoom,
        null,
      );
      await map.setCamera(camera);
    } catch (_) {}
  }
}

/// Wins the gesture arena once two fingers are down so the map can pan/zoom
/// without stealing one-finger scrolling from the parent list.
class _TwoFingerEagerGestureRecognizer extends OneSequenceGestureRecognizer {
  int _pointers = 0;

  @override
  void addAllowedPointer(PointerDownEvent event) {
    startTrackingPointer(event.pointer, event.transform);
    _pointers++;
    if (_pointers >= 2) {
      resolve(GestureDisposition.accepted);
    }
  }

  @override
  void handleEvent(PointerEvent event) {
    if (event is PointerUpEvent || event is PointerCancelEvent) {
      stopTrackingPointer(event.pointer);
    }
  }

  @override
  void didStopTrackingLastPointer(int pointer) {
    _pointers = 0;
  }

  @override
  void rejectGesture(int pointer) {
    stopTrackingPointer(pointer);
  }

  @override
  String get debugDescription => 'two-finger-eager';
}
