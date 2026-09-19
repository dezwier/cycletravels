import 'dart:async';

import 'package:flutter/material.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart';

import '../../core/config/map_config.dart';
import '../../core/config/mapbox_basemap_config.dart';
import '../../shared/models/geo_bounds.dart';
import '../../shared/models/osm_poi.dart';
import '../../shared/services/location_helper.dart';
import '../../shared/services/osm_poi_service.dart';
import '../../shell/map_chrome_insets.dart';
import 'map_control_buttons.dart';

class MapScreen extends StatefulWidget {
  const MapScreen({
    super.key,
    this.showControls = true,
    this.freezeGestures = false,
  });

  final bool showControls;
  final bool freezeGestures;

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  final OsmPoiService _poiService = OsmPoiService();

  MapboxMap? _map;
  CircleAnnotationManager? _poiManager;
  Cancelable? _poiTapCancelable;

  double _zoomLevel = MapConfig.initialZoom;
  double? _mapWidth;
  double? _mapHeight;
  bool _styleReady = false;
  Brightness? _appliedBrightness;
  ViewportState _viewport = CameraViewportState(
    center: Point(
      coordinates: Position(MapConfig.initialLng, MapConfig.initialLat),
    ),
    zoom: MapConfig.initialZoom,
  );

  List<OsmPoi> _displayedPois = [];
  final Map<String, OsmPoi> _poisByAnnotationId = {};
  bool _isDownloadingPois = false;
  bool _useCacheOnly = false;
  bool _centeringLocation = false;
  Timer? _debounceTimer;

  final Map<String, bool> _poiFilters = {
    'bike_shop': true,
    'camping': false,
    'water': false,
    'viewpoint': false,
  };

  final Map<String, Map<String, dynamic>> _categoryInfo = {
    'bike_shop': {
      'label': 'Bike Shop',
      'icon': Icons.pedal_bike,
      'color': const Color.fromARGB(255, 255, 34, 34),
    },
    'camping': {
      'label': 'Camping',
      'icon': Icons.forest,
      'color': Color.fromARGB(255, 46, 125, 50),
    },
    'water': {'label': 'Water', 'icon': Icons.water_drop, 'color': Colors.blue},
    'viewpoint': {
      'label': 'Viewpoint',
      'icon': Icons.camera_alt,
      'color': Color.fromARGB(255, 255, 184, 5),
    },
  };

  @override
  void dispose() {
    _debounceTimer?.cancel();
    _poiTapCancelable?.cancel();
    super.dispose();
  }

  Future<void> _onMapCreated(MapboxMap map) async {
    _map = map;
    final scaleBottom = MapChromeInsets.fabBottom(context);
    if (mounted) {
      setState(() => _viewport = const IdleViewportState());
    }
    await _applyGestureMode();
    try {
      await map.scaleBar.updateSettings(
        ScaleBarSettings(
          enabled: true,
          position: OrnamentPosition.BOTTOM_LEFT,
          marginBottom: scaleBottom,
          marginLeft: 12,
        ),
      );
      await map.compass.updateSettings(CompassSettings(enabled: false));
      await map.logo.updateSettings(LogoSettings(enabled: false));
      await map.attribution.updateSettings(AttributionSettings(enabled: false));
    } catch (_) {
      // Ornaments are best-effort.
    }
    _poiManager = await map.annotations.createCircleAnnotationManager();
    await _poiManager!.setCircleRadius(7.0);
    await _poiManager!.setCircleStrokeWidth(2.0);
    await _poiManager!.setCircleStrokeColor(Colors.white.toARGB32());
    _poiTapCancelable = _poiManager!.tapEvents(onTap: _onPoiAnnotationTap);
  }

  @override
  void didUpdateWidget(covariant MapScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.freezeGestures != widget.freezeGestures) {
      _applyGestureMode();
    }
  }

  Future<void> _applyGestureMode() async {
    final map = _map;
    if (map == null) return;
    final locked = widget.freezeGestures;
    try {
      await map.gestures.updateSettings(
        GesturesSettings(
          rotateEnabled: false,
          pitchEnabled: false,
          scrollEnabled: !locked,
          pinchToZoomEnabled: !locked,
          pinchPanEnabled: !locked,
          doubleTapToZoomInEnabled: !locked,
          doubleTouchToZoomOutEnabled: !locked,
          quickZoomEnabled: !locked,
          simultaneousRotateAndPinchToZoomEnabled: false,
        ),
      );
    } catch (_) {
      // Gesture settings are best-effort; the map still works.
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final brightness = Theme.of(context).brightness;
    if (_styleReady && _appliedBrightness != brightness) {
      _applyBasemapConfig(brightness);
    }
  }

  Future<void> _onStyleLoaded(StyleLoadedEventData _) async {
    if (!mounted) return;
    await _applyBasemapConfig(Theme.of(context).brightness);
    if (mounted) {
      setState(() => _styleReady = true);
    }
  }

  Future<void> _applyBasemapConfig(Brightness brightness) async {
    final map = _map;
    if (map == null) return;
    _appliedBrightness = brightness;
    try {
      await MapboxBasemapConfig.apply(map, brightness: brightness);
    } catch (_) {
      // Standard import config is optional.
    }
  }

  void _onCameraChange(CameraChangedEventData data) {
    final zoom = MapConfig.clampZoom(data.cameraState.zoom);
    if ((zoom - _zoomLevel).abs() > 0.01) {
      setState(() => _zoomLevel = zoom);
    }
    if (_useCacheOnly) {
      _debounceTimer?.cancel();
      _debounceTimer = Timer(const Duration(milliseconds: 300), () {
        _loadPoisFromCache();
      });
    }
  }

  Future<void> _setZoom(double zoom) async {
    final map = _map;
    if (map == null) return;
    final clamped = MapConfig.clampZoom(zoom);
    setState(() => _zoomLevel = clamped);
    await map.setCamera(CameraOptions(zoom: clamped));
  }

  Future<void> _centerOnLocation() async {
    if (_centeringLocation) return;
    final map = _map;
    if (map == null) return;
    setState(() => _centeringLocation = true);
    try {
      final fix = await LocationHelper.currentFix();
      if (!mounted) return;
      final zoom = _zoomLevel < MapConfig.locationZoom
          ? MapConfig.locationZoom
          : _zoomLevel;
      setState(() => _zoomLevel = zoom);
      await map.flyTo(
        CameraOptions(
          center: Point(coordinates: Position(fix.longitude, fix.latitude)),
          zoom: zoom,
          bearing: 0,
          pitch: 0,
        ),
        MapAnimationOptions(duration: 1200),
      );
    } on LocationException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error.message)));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not get current location')),
      );
    } finally {
      if (mounted) setState(() => _centeringLocation = false);
    }
  }

  Future<GeoBounds?> _visibleBounds() async {
    final map = _map;
    final width = _mapWidth;
    final height = _mapHeight;
    if (map == null || width == null || height == null) return null;
    try {
      final corners = await Future.wait([
        map.coordinateForPixel(ScreenCoordinate(x: 0, y: 0)),
        map.coordinateForPixel(ScreenCoordinate(x: width, y: 0)),
        map.coordinateForPixel(ScreenCoordinate(x: 0, y: height)),
        map.coordinateForPixel(ScreenCoordinate(x: width, y: height)),
      ]);
      final lats = corners.map((p) => p.coordinates.lat.toDouble()).toList();
      final lngs = corners.map((p) => p.coordinates.lng.toDouble()).toList();
      return GeoBounds(
        south: lats.reduce((a, b) => a < b ? a : b),
        north: lats.reduce((a, b) => a > b ? a : b),
        west: lngs.reduce((a, b) => a < b ? a : b),
        east: lngs.reduce((a, b) => a > b ? a : b),
      );
    } catch (_) {
      return null;
    }
  }

  List<String> get _activeCategories => _poiFilters.entries
      .where((entry) => entry.value)
      .map((entry) => entry.key)
      .toList();

  Future<void> _loadPoisFromCache() async {
    if (!_useCacheOnly) return;
    final bounds = await _visibleBounds();
    if (bounds == null || !mounted) return;
    final active = _activeCategories;
    if (active.isEmpty) {
      setState(() => _displayedPois = []);
      await _syncPoiAnnotations();
      return;
    }
    final cached = _poiService.getAllCachedPois(
      bounds: bounds,
      categories: active,
    );
    if (!mounted) return;
    setState(() => _displayedPois = cached);
    await _syncPoiAnnotations();
  }

  Future<void> _downloadPoisForCurrentView() async {
    if (_isDownloadingPois) return;
    if (_zoomLevel < 10) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please zoom in more to download POIs')),
      );
      return;
    }
    final bounds = await _visibleBounds();
    if (!mounted) return;
    if (bounds == null) return;
    final active = _activeCategories;
    if (active.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please enable at least one POI category'),
        ),
      );
      return;
    }

    setState(() => _isDownloadingPois = true);
    try {
      final pois = await _poiService.fetchPoisInBounds(
        bounds: bounds,
        categories: active,
        useCache: false,
      );
      if (!mounted) return;
      _poiService.cachePois(bounds: bounds, categories: active, pois: pois);
      setState(() {
        _useCacheOnly = true;
        _isDownloadingPois = false;
      });
      await _loadPoisFromCache();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Downloaded ${pois.length} POIs. Now loading from cache.',
          ),
          duration: const Duration(seconds: 2),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _isDownloadingPois = false);
      final errorMessage = e.toString().replaceFirst('Exception: ', '');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(errorMessage),
          duration: const Duration(seconds: 4),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  void _togglePoiFilter(String category) {
    setState(() {
      _poiFilters[category] = !(_poiFilters[category] ?? false);
    });
    if (_useCacheOnly) {
      _loadPoisFromCache();
    } else {
      _syncPoiAnnotations();
    }
  }

  Color _colorForPoi(OsmPoi poi) {
    switch (poi.type) {
      case 'bicycle':
        return const Color.fromARGB(255, 255, 34, 34);
      case 'drinking_water':
        return Colors.blue;
      case 'camp_site':
        return const Color.fromARGB(255, 46, 125, 50);
      case 'viewpoint':
        return const Color.fromARGB(255, 255, 184, 5);
      default:
        return Colors.blue;
    }
  }

  IconData _iconForPoi(OsmPoi poi) {
    switch (poi.type) {
      case 'bicycle':
        return Icons.pedal_bike;
      case 'drinking_water':
        return Icons.water_drop;
      case 'camp_site':
        return Icons.forest;
      case 'viewpoint':
        return Icons.camera_alt;
      default:
        return Icons.place;
    }
  }

  Future<void> _syncPoiAnnotations() async {
    final manager = _poiManager;
    if (manager == null) return;
    await manager.deleteAll();
    _poisByAnnotationId.clear();
    if (_displayedPois.isEmpty) return;

    final options = <CircleAnnotationOptions>[];
    for (final poi in _displayedPois) {
      options.add(
        CircleAnnotationOptions(
          geometry: Point(
            coordinates: Position(
              poi.position.longitude,
              poi.position.latitude,
            ),
          ),
          circleColor: _colorForPoi(poi).toARGB32(),
        ),
      );
    }
    final created = await manager.createMulti(options);
    for (var i = 0; i < created.length; i++) {
      final annotation = created[i];
      if (annotation == null || i >= _displayedPois.length) continue;
      _poisByAnnotationId[annotation.id] = _displayedPois[i];
    }
  }

  void _onPoiAnnotationTap(CircleAnnotation annotation) {
    final poi = _poisByAnnotationId[annotation.id];
    if (poi == null || !mounted) return;
    _showPoiInfo(poi);
  }

  void _showPoiInfo(OsmPoi poi) {
    showModalBottomSheet(
      context: context,
      builder: (context) => Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(_iconForPoi(poi), color: _colorForPoi(poi), size: 32),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    poi.name,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
              ],
            ),
            if (poi.type != null) ...[
              const SizedBox(height: 8),
              Text(
                'Type: ${poi.type}',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ],
            if (poi.tags != null && poi.tags!.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text('Details:', style: Theme.of(context).textTheme.titleSmall),
              const SizedBox(height: 4),
              ...poi.tags!.entries.take(5).map((entry) {
                if (entry.key == 'name' || entry.key == 'name:en') {
                  return const SizedBox.shrink();
                }
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Text(
                    '${entry.key}: ${entry.value}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                );
              }),
            ],
            const SizedBox(height: 16),
            Text(
              'Coordinates: ${poi.position.latitude.toStringAsFixed(6)}, ${poi.position.longitude.toStringAsFixed(6)}',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(
                  context,
                ).textTheme.bodySmall?.color?.withValues(alpha: 0.6),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!MapConfig.hasMapboxAccessToken) {
      return const ColoredBox(
        color: Color(0xFFE8DFD4),
        child: Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'Mapbox token missing — add MAPBOX_ACCESS_TOKEN via ./run.sh',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth.isFinite && constraints.maxHeight.isFinite) {
          _mapWidth = constraints.maxWidth;
          _mapHeight = constraints.maxHeight;
        }
        return Stack(
          fit: StackFit.expand,
          children: [
            MapWidget(
              key: const ValueKey('cycle_travels_map'),
              styleUri: MapboxStyles.STANDARD,
              viewport: _viewport,
              onMapCreated: _onMapCreated,
              onStyleLoadedListener: _onStyleLoaded,
              onCameraChangeListener: _onCameraChange,
            ),
            if (!_styleReady)
              const IgnorePointer(
                child: ColoredBox(
                  color: Color(0x66000000),
                  child: Center(
                    child: SizedBox(
                      width: 28,
                      height: 28,
                      child: CircularProgressIndicator(strokeWidth: 2.5),
                    ),
                  ),
                ),
              ),
            if (widget.showControls) ...[
              Positioned(
                top: MapChromeInsets.profileHudBottom(context) + 8,
                right: 12,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 280),
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: _poiFilters.keys.map((category) {
                        final isActive = _poiFilters[category] ?? false;
                        final info = _categoryInfo[category] ?? {};
                        final label = info['label'] as String? ?? category;
                        final icon = info['icon'] as IconData? ?? Icons.place;
                        final color = info['color'] as Color? ?? Colors.blue;
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Material(
                            color: isActive ? color : Colors.grey[300],
                            borderRadius: BorderRadius.circular(24),
                            elevation: 2,
                            child: InkWell(
                              onTap: () => _togglePoiFilter(category),
                              borderRadius: BorderRadius.circular(24),
                              child: Container(
                                width: 120,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 8,
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      icon,
                                      color: isActive
                                          ? Colors.white
                                          : Colors.grey[700],
                                      size: 18,
                                    ),
                                    const SizedBox(width: 6),
                                    Flexible(
                                      child: Text(
                                        label,
                                        style: TextStyle(
                                          color: isActive
                                              ? Colors.white
                                              : Colors.grey[700],
                                          fontSize: 12,
                                          fontWeight: isActive
                                              ? FontWeight.w600
                                              : FontWeight.normal,
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                ),
              ),
              MapControlButtons(
                currentZoom: _zoomLevel,
                onZoomChanged: _setZoom,
                onCenterLocation: _centerOnLocation,
                locationBusy: _centeringLocation,
                leadingActions: [
                  PoiDownloadFab(
                    onPressed: _isDownloadingPois
                        ? null
                        : _downloadPoisForCurrentView,
                    busy: _isDownloadingPois,
                    cached: _useCacheOnly,
                  ),
                ],
              ),
            ],
          ],
        );
      },
    );
  }
}
