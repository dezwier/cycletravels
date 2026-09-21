import 'dart:async';

import 'package:flutter/material.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart';

import '../../core/config/map_config.dart';
import '../../core/config/mapbox_basemap_config.dart';
import '../../shared/services/auth_service.dart';
import '../../shared/services/location_helper.dart';
import '../../shell/map_chrome_insets.dart';
import '../rides/rides_filter_drawer.dart';
import '../rides/rides_filter_store.dart';
import 'activity_info_overlay.dart';
import 'map_control_buttons.dart';
import 'map_ride_info.dart';
import 'map_settings_store.dart';
import 'user_rides_layer.dart';

class MapScreen extends StatefulWidget {
  const MapScreen({
    super.key,
    this.showControls = true,
    this.freezeGestures = false,
  });

  final bool showControls;
  final bool freezeGestures;

  @override
  State<MapScreen> createState() => MapScreenState();
}

class MapScreenState extends State<MapScreen> {
  MapboxMap? _map;
  late final UserRidesLayer _rides = UserRidesLayer(
    onSelectionChanged: _onRideSelected,
  );
  MapRideInfo? _selectedRide;
  List<List<double>> _overlayPreview = const [];
  String? _overlayRouteColor;
  List<List<double>>? _pendingPreview;
  String? _pendingRouteColor;
  final RidesFilterStore _filters = RidesFilterStore.instance;
  Timer? _filterDebounce;
  int _heardFilterGeneration = -1;

  bool _styleReady = false;
  Brightness? _appliedBrightness;
  bool _centeringLocation = false;
  late final Future<LocationFix?> _startupFix;
  ViewportState _viewport = CameraViewportState(
    center: Point(
      coordinates: Position(MapConfig.initialLng, MapConfig.initialLat),
    ),
    zoom: MapConfig.initialZoom,
  );

  @override
  void initState() {
    super.initState();
    AuthService.loginListenable.addListener(_onAuthChanged);
    RideMapRefresh.tick.addListener(_onRidesChanged);
    _filters.addListener(_onFilterChanged);
    MapSettingsStore.instance.addListener(_onMapSettingsChanged);
    unawaited(_filters.ensureLoaded());
    unawaited(MapSettingsStore.instance.ensureLoaded());
    _startupFix = _loadStartupFix();
  }

  Future<LocationFix?> _loadStartupFix() async {
    try {
      return await LocationHelper.currentFix();
    } catch (_) {
      return null;
    }
  }

  @override
  void dispose() {
    _filterDebounce?.cancel();
    AuthService.loginListenable.removeListener(_onAuthChanged);
    RideMapRefresh.tick.removeListener(_onRidesChanged);
    _filters.removeListener(_onFilterChanged);
    MapSettingsStore.instance.removeListener(_onMapSettingsChanged);
    _rides.dispose();
    super.dispose();
  }

  void _onAuthChanged() {
    if (AuthService.isLoggedIn) {
      _rides.refresh();
    } else {
      _rides.clear();
    }
  }

  void _onRideSelected(MapRideInfo? ride) {
    if (!mounted) return;
    setState(() {
      _selectedRide = ride;
      if (ride == null) {
        _overlayPreview = const [];
        _overlayRouteColor = null;
        _pendingPreview = null;
        _pendingRouteColor = null;
        return;
      }
      _overlayPreview =
          _rides.lineCoordinates(ride.id) ?? _pendingPreview ?? const [];
      _overlayRouteColor =
          _rides.routeColor(ride.id) ?? _pendingRouteColor;
      _pendingPreview = null;
      _pendingRouteColor = null;
    });
  }

  void _onRidesChanged() => _rides.scheduleRefresh(merge: RideMapRefresh.merge);

  void _onFilterChanged() {
    if (!mounted) return;
    if (_heardFilterGeneration == _filters.generation) return;
    _heardFilterGeneration = _filters.generation;
    _filterDebounce?.cancel();
    _filterDebounce = Timer(const Duration(milliseconds: 300), () {
      _rides.refresh();
    });
  }

  Future<void> showRide(
    MapRideInfo ride, {
    double? minLat,
    double? maxLat,
    double? minLng,
    double? maxLng,
    List<List<double>>? preview,
    String? routeColor,
  }) async {
    _pendingPreview = preview;
    _pendingRouteColor = routeColor;
    await _rides.selectRide(ride);
    if (!mounted) return;
    await _fitRide(
      ride.id,
      minLat: minLat,
      maxLat: maxLat,
      minLng: minLng,
      maxLng: maxLng,
    );
  }

  Future<void> _fitRide(
    String id, {
    double? minLat,
    double? maxLat,
    double? minLng,
    double? maxLng,
  }) async {
    final map = _map;
    if (map == null) return;
    final points = _fitPoints(
      id,
      minLat: minLat,
      maxLat: maxLat,
      minLng: minLng,
      maxLng: maxLng,
    );
    if (points.isEmpty) return;
    try {
      final padding = MbxEdgeInsets(
        top: MapChromeInsets.topRowHeight + 28,
        left: 48,
        bottom: MapChromeInsets.bottomRowHeight + 96,
        right: 48,
      );
      final camera = await map.cameraForCoordinatesPadding(
        points,
        CameraOptions(bearing: 0, pitch: 0),
        padding,
        MapConfig.maxZoom,
        null,
      );
      await map.flyTo(camera, MapAnimationOptions(duration: 600));
    } catch (_) {}
  }

  List<Point> _fitPoints(
    String id, {
    double? minLat,
    double? maxLat,
    double? minLng,
    double? maxLng,
  }) {
    if (minLat != null && maxLat != null && minLng != null && maxLng != null) {
      var south = minLat;
      var north = maxLat;
      var west = minLng;
      var east = maxLng;
      if ((north - south).abs() < 0.0002) {
        south -= 0.01;
        north += 0.01;
      }
      if ((east - west).abs() < 0.0002) {
        west -= 0.01;
        east += 0.01;
      }
      return [
        Point(coordinates: Position(west, south)),
        Point(coordinates: Position(east, north)),
      ];
    }
    final coords = _rides.lineCoordinates(id);
    if (coords == null) return const [];
    return [
      for (final pair in coords) Point(coordinates: Position(pair[0], pair[1])),
    ];
  }

  Future<void> _onMapCreated(MapboxMap map) async {
    _map = map;
    final scaleBottom = MapChromeInsets.scaleBarBottom;
    final scaleLeft = MapChromeInsets.scaleBarLeft;
    if (mounted) {
      setState(() => _viewport = const IdleViewportState());
    }
    try {
      final fix = await _startupFix;
      await map.setCamera(
        CameraOptions(
          center: Point(
            coordinates: Position(
              fix?.longitude ?? MapConfig.initialLng,
              fix?.latitude ?? MapConfig.initialLat,
            ),
          ),
          zoom: MapConfig.initialZoom,
          bearing: 0,
          pitch: 0,
        ),
      );
    } catch (_) {}
    await _applyGestureMode();
    try {
      await map.scaleBar.updateSettings(
        ScaleBarSettings(
          enabled: true,
          position: OrnamentPosition.BOTTOM_LEFT,
          marginBottom: scaleBottom,
          marginLeft: scaleLeft,
        ),
      );
      await map.compass.updateSettings(CompassSettings(enabled: false));
      await map.logo.updateSettings(LogoSettings(enabled: false));
      await map.attribution.updateSettings(AttributionSettings(enabled: false));
    } catch (_) {
      // Ornaments are best-effort.
    }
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
    await _rides.attach(_map!);
    if (mounted) {
      setState(() => _styleReady = true);
    }
  }

  void _onMapSettingsChanged() {
    if (!_styleReady || !mounted) return;
    unawaited(_applyBasemapConfig(Theme.of(context).brightness));
  }

  Future<void> _applyBasemapConfig(Brightness brightness) async {
    final map = _map;
    if (map == null) return;
    _appliedBrightness = brightness;
    try {
      await MapboxBasemapConfig.apply(
        map,
        brightness: brightness,
        showPlaceLabels: MapSettingsStore.instance.showPlaceLabels,
      );
    } catch (_) {
      // Standard import config is optional.
    }
  }

  Future<void> _centerOnLocation() async {
    if (_centeringLocation) return;
    final map = _map;
    if (map == null) return;
    setState(() => _centeringLocation = true);
    try {
      final fix = await LocationHelper.currentFix();
      if (!mounted) return;
      final currentZoom = MapConfig.clampZoom(
        (await map.getCameraState()).zoom,
      );
      final zoom = currentZoom < MapConfig.locationZoom
          ? MapConfig.locationZoom
          : currentZoom;
      await map.flyTo(
        CameraOptions(
          center: Point(coordinates: Position(fix.longitude, fix.latitude)),
          zoom: zoom,
          bearing: 0,
          pitch: 0,
        ),
        MapAnimationOptions(duration: 500),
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

    return Stack(
      fit: StackFit.expand,
      children: [
        MapWidget(
          key: const ValueKey('cycle_travels_map'),
          styleUri: MapboxStyles.STANDARD,
          viewport: _viewport,
          onMapCreated: _onMapCreated,
          onStyleLoadedListener: _onStyleLoaded,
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
        if (_selectedRide != null && widget.showControls)
          ActivityInfoOverlay(
            ride: _selectedRide!,
            preview: _overlayPreview,
            routeColor: _overlayRouteColor,
          ),
        if (widget.showControls)
          ListenableBuilder(
            listenable: _filters,
            builder: (context, _) {
              return MapControlButtons(
                onCenterLocation: _centerOnLocation,
                locationBusy: _centeringLocation,
                filterActive: _filters.filter.hasActiveFilters,
                onFilter: () => RidesFilterDrawer.show(context),
              );
            },
          ),
      ],
    );
  }
}
