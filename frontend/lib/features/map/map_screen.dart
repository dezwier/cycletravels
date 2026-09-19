import 'package:flutter/material.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart';

import '../../core/config/map_config.dart';
import '../../core/config/mapbox_basemap_config.dart';
import '../../shared/services/auth_service.dart';
import '../../shared/services/location_helper.dart';
import '../../shell/map_chrome_insets.dart';
import 'activity_info_overlay.dart';
import 'map_control_buttons.dart';
import 'map_ride_info.dart';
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
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  MapboxMap? _map;
  late final UserRidesLayer _rides = UserRidesLayer(
    onSelectionChanged: _onRideSelected,
  );
  MapRideInfo? _selectedRide;

  double _zoomLevel = MapConfig.initialZoom;
  bool _styleReady = false;
  Brightness? _appliedBrightness;
  bool _centeringLocation = false;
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
  }

  @override
  void dispose() {
    AuthService.loginListenable.removeListener(_onAuthChanged);
    RideMapRefresh.tick.removeListener(_onRidesChanged);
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
    setState(() => _selectedRide = ride);
  }

  void _onRidesChanged() => _rides.refresh();

  Future<void> _onMapCreated(MapboxMap map) async {
    _map = map;
    final scaleBottom = MapChromeInsets.scaleBarBottom;
    final scaleLeft = MapChromeInsets.scaleBarLeft;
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
          onCameraChangeListener: _onCameraChange,
          onMapIdleListener: (_) => _rides.scheduleRefresh(),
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
            onClose: () => _rides.clearSelection(),
          ),
        if (widget.showControls)
          MapControlButtons(
            currentZoom: _zoomLevel,
            onZoomChanged: _setZoom,
            onCenterLocation: _centerOnLocation,
            locationBusy: _centeringLocation,
          ),
      ],
    );
  }
}
