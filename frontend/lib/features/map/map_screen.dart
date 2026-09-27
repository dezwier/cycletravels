import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart';

import '../../core/config/map_config.dart';
import '../../core/config/mapbox_basemap_config.dart';
import '../../shared/services/auth_service.dart';
import '../../shared/services/location_helper.dart';
import '../../shared/services/route_builder_api_service.dart';
import '../../shared/widgets/app_banner.dart';
import '../../shell/map_chrome_insets.dart';
import '../../theme/map_chrome_theme.dart';
import '../../widgets/chrome_fab.dart';
import '../map/ride_line_style.dart';
import '../rides/ride_list_tile.dart';
import '../rides/rides_filter_drawer.dart';
import '../rides/rides_filter_store.dart';
import '../routes/elevation_profile_chart.dart';
import '../routes/route_along.dart';
import '../routes/route_builder_controller.dart';
import '../routes/route_builder_layer.dart';
import '../routes/route_builder_settings.dart';
import '../routes/route_builder_sheet.dart';
import '../routes/route_builder_waypoint_delete.dart';
import '../routes/waypoint_insert.dart';
import 'activity_info_overlay.dart';
import 'detail_map_view.dart';
import 'map_control_buttons.dart';
import 'two_finger_map.dart';
import 'map_ride_info.dart';
import 'map_settings_store.dart';
import 'user_rides_layer.dart';

class MapScreen extends StatefulWidget {
  const MapScreen({
    super.key,
    this.showControls = true,
    this.freezeGestures = false,
    this.onBuilderActiveChanged,
    this.onBuilderStopped,
  });

  final bool showControls;
  final bool freezeGestures;
  final ValueChanged<bool>? onBuilderActiveChanged;
  final ValueChanged<bool>? onBuilderStopped;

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
  late final RouteBuilderController _builder = RouteBuilderController();
  late final RouteBuilderLayer _builderLayer = RouteBuilderLayer();
  bool _builderActive = false;
  bool _detailActive = false;
  DetailMapView? _detailView;
  int _detailEpoch = 0;
  int _detailPaint = 0;
  final ValueNotifier<double> _builderSheetHeight = ValueNotifier(0);
  Timer? _sheetFitTimer;
  int _fitGeneration = 0;
  bool _followReady = false;
  List<Position>? _followPositions;
  CoordinateBounds? _followBounds;
  Position? _followFocus;
  double? _followTarget;
  bool _followBusy = false;
  RouteCursor? _cursorTarget;
  bool _cursorBusy = false;
  int _cameraMove = 0;
  final ValueNotifier<RouteCursor?> _builderCursor = ValueNotifier(null);
  final ValueNotifier<Offset?> _builderCursorAnchor = ValueNotifier(null);
  int _builderCursorRouteKey = 0;
  double _scaleMarginBottom = -1;
  bool _scaleEnabled = true;
  double _scaleOpacity = 1;
  int? _selectedWaypoint;
  int? _replacingIndex;
  Offset? _deleteAnchor;
  bool _savingRoute = false;
  String? _suggestedTitle;

  static const _builderTapId = 'route-builder-map-tap';
  static const _builderPointTapId = 'route-builder-point-tap';
  static const _builderLabelTapId = 'route-builder-label-tap';
  static const _builderPointLongId = 'route-builder-point-long';
  static const _builderLabelLongId = 'route-builder-label-long';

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

  bool get isBuilderActive => _builderActive;

  @override
  void initState() {
    super.initState();
    AuthService.loginListenable.addListener(_onAuthChanged);
    MapSettingsStore.instance.addListener(_onMapSettingsChanged);
    _builder.addListener(_onBuilderChanged);
    _builderSheetHeight.addListener(_onBuilderChromeChanged);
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
    AuthService.loginListenable.removeListener(_onAuthChanged);
    MapSettingsStore.instance.removeListener(_onMapSettingsChanged);
    _builder.removeListener(_onBuilderChanged);
    _builderSheetHeight.removeListener(_onBuilderChromeChanged);
    _sheetFitTimer?.cancel();
    _unbindBuilderInteractions();
    _builderSheetHeight.dispose();
    _builderCursor.dispose();
    _builderCursorAnchor.dispose();
    _builder.dispose();
    _builderLayer.dispose();
    _rides.dispose();
    super.dispose();
  }

  void _onAuthChanged() {
    if (AuthService.isLoggedIn || !mounted) return;
    if (_builderActive) {
      stopBuilder();
      return;
    }
    setState(() {
      _selectedRide = null;
      _overlayPreview = const [];
      _overlayRouteColor = null;
      _pendingPreview = null;
      _pendingRouteColor = null;
    });
  }

  void _onRideSelected(MapRideInfo? ride) {
    if (_builderActive) return;
    unawaited(_builderLayer.clear());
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
      _overlayRouteColor = _rides.routeColor(ride.id) ?? _pendingRouteColor;
      _pendingPreview = null;
      _pendingRouteColor = null;
    });
  }

  void _onBuilderChanged() {
    if (!_builderActive) return;
    unawaited(_builderLayer.paint(_builder, selectedIndex: _selectedWaypoint));
    final coords = _builder.coordinates;
    final routeKey = Object.hash(
      coords.length,
      coords.isEmpty ? 0 : coords.first[0],
      coords.isEmpty ? 0 : coords.last[1],
      _builder.distanceM,
    );
    if (routeKey != _builderCursorRouteKey) {
      _builderCursorRouteKey = routeKey;
      _clearBuilderCursor();
      _scheduleFitBuilderRoute();
    }
    unawaited(_syncScaleBar());
    final selected = _selectedWaypoint;
    if (selected != null && selected >= _builder.waypoints.length) {
      _clearWaypointSelection();
      return;
    }
    if (_replacingIndex != null &&
        _replacingIndex! >= _builder.waypoints.length) {
      _replacingIndex = null;
    }
    if (selected != null) {
      unawaited(_syncDeleteAnchor());
    }
  }

  void _onBuilderChromeChanged() {
    unawaited(_syncScaleBar());
    final sheet = _builderSheetHeight.value;
    if (!_builderActive || sheet <= 0 || !_followReady) return;
    unawaited(_queueFollow(sheet));
  }

  /// Fit after the drawer stops, including the low and mid heights.
  void _scheduleFitBuilderRoute() {
    if (!_builderActive) return;
    if (_builder.coordinates.length < 2) {
      return;
    }
    _sheetFitTimer?.cancel();
    _sheetFitTimer = Timer(const Duration(milliseconds: 160), () {
      if (!mounted) return;
      _fitBuilderRouteToSheet();
    });
  }

  void _fitBuilderRouteToSheet() {
    if (!mounted || !_builderActive || _builder.coordinates.length < 2) return;
    final raw = _builderSheetHeight.value;
    final sheet = raw > 0 ? raw : RouteBuilderSheet.peekHeight(context);
    _fitBuilderRoute(sheetHeight: sheet);
  }

  double _builderSheetExtent(BuildContext context) {
    if (!_builderActive || !_builder.canPreview) return 0;
    if (_builderSheetHeight.value > 0) return _builderSheetHeight.value;
    return RouteBuilderSheet.peekHeight(context);
  }

  double _builderChromeOpacity(BuildContext context) {
    if (!_builderActive) return 1;
    return MapChromeInsets.builderChromeOpacity(
      sheetHeight: _builderSheetExtent(context),
      screenHeight: MediaQuery.sizeOf(context).height,
      maxFraction: RouteBuilderSheet.maxFraction,
    );
  }

  Future<void> _syncScaleBar() async {
    final map = _map;
    if (map == null || !mounted) return;
    final media = MediaQuery.of(context);
    final opacity = _builderChromeOpacity(context);
    final enabled = opacity > 0;
    final bottom = _builderActive
        ? MapChromeInsets.builderScaleMargin(
            sheetHeight: _builderSheetExtent(context),
            paddingBottom: media.padding.bottom,
          )
        : MapChromeInsets.scaleBarBottom;
    if (enabled == _scaleEnabled &&
        (bottom - _scaleMarginBottom).abs() < 1 &&
        (opacity - _scaleOpacity).abs() < 0.02) {
      return;
    }
    _scaleEnabled = enabled;
    _scaleMarginBottom = bottom;
    _scaleOpacity = opacity;
    try {
      await map.scaleBar.updateSettings(
        ScaleBarSettings(
          enabled: enabled,
          position: OrnamentPosition.BOTTOM_LEFT,
          marginBottom: bottom,
          marginLeft: MapChromeInsets.scaleBarLeft,
          textColor: MapChromeInsets.scaleBarArgb(0xff000000, opacity),
          primaryColor: MapChromeInsets.scaleBarArgb(0xff000000, opacity),
          secondaryColor: MapChromeInsets.scaleBarArgb(0xffffffff, opacity),
        ),
      );
    } catch (_) {}
  }

  void startBuilder({TrackBuilderSeed? seed}) {
    if (_builderActive) return;
    _detailEpoch++;
    _clearWaypointSelection();
    _clearBuilderCursor();
    _sheetFitTimer?.cancel();
    _suggestedTitle = seed?.title;
    setState(() {
      _builderActive = true;
      _selectedRide = null;
      _overlayPreview = const [];
      _overlayRouteColor = null;
      _pendingPreview = null;
      _pendingRouteColor = null;
    });
    widget.onBuilderActiveChanged?.call(true);
    unawaited(_openBuilder(seed));
    unawaited(_refreshBasemap());
    unawaited(_syncScaleBar());
  }

  Future<void> _openBuilder(TrackBuilderSeed? seed) async {
    await _enableBuilderOnMap();
    if (!mounted || !_builderActive) return;
    if (seed != null && seed.waypoints.isNotEmpty) {
      _builder.loadSeed(seed);
    }
    if (_builder.coordinates.length < 2) {
      if (seed == null || seed.waypoints.length < 2) {
        await _applyBuilderDefaultZoom();
      }
      return;
    }
    await Future<void>.delayed(const Duration(milliseconds: 32));
    if (!mounted || !_builderActive) return;
    final sheet = _builderSheetHeight.value;
    _fitBuilderRoute(
      sheetHeight: sheet > 0 ? sheet : RouteBuilderSheet.peekHeight(context),
    );
  }

  void stopBuilder({bool saved = false}) {
    if (!_builderActive &&
        _builder.waypoints.isEmpty &&
        _builder.coordinates.isEmpty) {
      return;
    }
    _unbindBuilderInteractions();
    _clearWaypointSelection();
    _clearBuilderCursor();
    _sheetFitTimer?.cancel();
    _cancelFollow();
    _suggestedTitle = null;
    _builderActive = false;
    _builder.removeListener(_onBuilderChanged);
    _builder.clear();
    _builder.addListener(_onBuilderChanged);
    _builderSheetHeight.value = 0;
    // The ride underneath is unchanged, so the next publish must draw it again.
    _detailView = null;
    if (mounted) {
      setState(() => _viewport = const IdleViewportState());
    }
    final move = ++_cameraMove;
    unawaited(_resetMapPadding(move));
    final epoch = ++_detailEpoch;
    unawaited(_releaseDetail(epoch));
    widget.onBuilderActiveChanged?.call(false);
    widget.onBuilderStopped?.call(saved);
    unawaited(_refreshBasemap());
    unawaited(_syncScaleBar());
  }

  Future<void> showCatalogRoute(ActivityListItem item) async {
    if (_builderActive) stopBuilder();
    setState(() {
      _selectedRide = item.ride;
      _overlayPreview = item.preview;
      _overlayRouteColor = item.routeColor;
      _pendingPreview = null;
      _pendingRouteColor = null;
    });
    final map = _map;
    if (map != null) {
      await _builderLayer.attach(map);
      await _builderLayer.paintLine(item.preview);
    }
    if (!mounted) return;
    await _fitRide(
      item.ride.id,
      minLat: item.minLat,
      maxLat: item.maxLat,
      minLng: item.minLng,
      maxLng: item.maxLng,
      fallback: item.preview,
    );
  }

  Future<void> _saveBuilder() async {
    if (!_builderActive || _savingRoute || !_builder.canSave) return;
    if (!AuthService.isLoggedIn) {
      AppBanner.show(context, 'Please log in to save a route');
      return;
    }
    final title = await _promptRouteTitle();
    if (title == null || title.trim().isEmpty || !mounted) return;
    setState(() => _savingRoute = true);
    try {
      final saved = await RouteBuilderApiService().save(
        title: title.trim(),
        coordinates: _builder.coordinates,
        elevations: _builder.elevations,
        distanceM: _builder.distanceM ?? 0,
        durationS: _builder.durationS,
        elevationM: _builder.elevationM,
        elevationLossM: _builder.elevationLossM,
        waypoints: [for (final point in _builder.waypoints) point.lngLat],
        builderPrefs: {
          if (_builder.surface != null) 'surface': _builder.surface,
          if (_builder.directness != null) 'directness': _builder.directness,
          if (_builder.elevation != null) 'elevation': _builder.elevation,
        },
        elevationProfile: _builder.elevationProfile,
        surfaceMix: _builder.surfaceMix,
        routeId: _builder.editingRouteId,
      );
      if (!mounted) return;
      final item = ActivityListItem.fromJson(saved);
      stopBuilder(saved: true);
      await showCatalogRoute(item);
      if (!mounted) return;
      AppBanner.show(context, 'Route saved');
    } catch (error) {
      if (!mounted) return;
      AppBanner.show(context, error.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _savingRoute = false);
    }
  }

  Future<String?> _promptRouteTitle() {
    final draft = TextEditingController(
      text: _suggestedTitle?.trim().isNotEmpty == true
          ? _suggestedTitle!.trim()
          : 'Route, ${DateFormat('d MMM').format(DateTime.now())}',
    );
    return showDialog<String>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Save route'),
          content: TextField(
            controller: draft,
            autofocus: true,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Name'),
            onSubmitted: (value) => Navigator.of(context).pop(value),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(draft.text),
              child: const Text('Save'),
            ),
          ],
        );
      },
    ).whenComplete(draft.dispose);
  }

  Future<void> _resetBuilder() async {
    if (!_builder.hasStart) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Reset route?'),
          content: const Text('This removes every waypoint from the map.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Reset'),
            ),
          ],
        );
      },
    );
    if (confirmed == true && mounted) _builder.clear();
  }

  Future<void> _enableBuilderOnMap() async {
    final map = _map;
    if (map == null) return;
    await _rides.setSelectionEnabled(false);
    await _rides.setVisible(false);
    await _builderLayer.attach(map);
    _bindBuilderInteractions(map);
    await _builderLayer.paint(_builder, selectedIndex: _selectedWaypoint);
  }

  Future<void> _applyBuilderDefaultZoom() async {
    final map = _map;
    if (map == null) return;
    LocationFix? fix;
    try {
      fix = await LocationHelper.currentFix();
    } catch (_) {
      try {
        fix = await _startupFix;
      } catch (_) {}
    }
    if (!mounted || !_builderActive) return;
    try {
      await map.flyTo(
        CameraOptions(
          center: Point(
            coordinates: Position(
              fix?.longitude ?? MapConfig.initialLng,
              fix?.latitude ?? MapConfig.initialLat,
            ),
          ),
          zoom: MapConfig.clampZoom(MapConfig.builderLocationZoom),
          bearing: 0,
          pitch: 0,
        ),
        MapAnimationOptions(duration: 500),
      );
    } catch (_) {}
  }

  Future<void> _resetMapPadding(int move) async {
    final map = _map;
    if (map == null) return;
    try {
      await map.cancelCameraAnimation();
      final camera = await map.getCameraState();
      if (!mounted || move != _cameraMove || _builderActive || _detailActive) {
        return;
      }
      await map.setCamera(
        CameraOptions(
          center: Point(coordinates: camera.center.coordinates),
          zoom: camera.zoom,
          bearing: camera.bearing,
          pitch: camera.pitch,
          padding: MbxEdgeInsets(top: 0, left: 0, bottom: 0, right: 0),
        ),
      );
    } catch (_) {}
  }

  void _fitBuilderRoute({double? sheetHeight}) {
    if (!mounted || !_builderActive) return;
    final line = _builder.coordinates.length >= 2
        ? _builder.coordinates
        : [for (final point in _builder.waypoints) point.lngLat];
    final positions = [
      for (final point in line)
        if (point.length >= 2) Position(point[0], point[1]),
    ];
    if (positions.length < 2) return;
    final sheet = sheetHeight ?? _builderSheetExtent(context);
    unawaited(
      _showFrame(
        sheet: sheet > 0 ? sheet : RouteBuilderSheet.peekHeight(context),
        positions: positions,
      ),
    );
  }

  void showDetail(DetailMapView view) {
    if (!mounted || _builderActive) return;
    final previous = _detailView;
    final opening = !_detailActive;
    final first = opening || previous == null;
    _detailActive = true;
    _detailView = view;
    if (opening) unawaited(_refreshBasemap());
    final contentChanged = first || _detailContentChanged(previous, view);
    final cursorChanged = first || _detailCursorChanged(previous, view);
    final sheetChanged =
        previous == null || (previous.sheetHeight - view.sheetHeight).abs() >= 1;
    if (!contentChanged) {
      if (cursorChanged) unawaited(_moveDetailCursor(view.cursor));
      if (sheetChanged && _followReady && view.sheetHeight > 0) {
        unawaited(_queueFollow(view.sheetHeight));
      }
      return;
    }
    _detailEpoch++;
    unawaited(_paintDetail(view));
    _frameDetail(view);
  }

  void recenterDetail() {
    final view = _detailView;
    if (!mounted || !_detailActive || view == null) return;
    _frameDetail(view);
  }

  void clearDetail() {
    if (!_detailActive && _detailView == null) return;
    _detailActive = false;
    _detailView = null;
    _cancelFollow();
    _clearBuilderCursor();
    final epoch = ++_detailEpoch;
    if (_builderActive) return;
    if (mounted) setState(() => _viewport = const IdleViewportState());
    final move = ++_cameraMove;
    unawaited(_resetMapPadding(move));
    unawaited(_refreshBasemap());
    unawaited(_releaseDetail(epoch));
  }

  Future<void> _releaseDetail(int epoch) async {
    await Future<void>.delayed(Duration.zero);
    if (!mounted || epoch != _detailEpoch || _builderActive || _detailActive) {
      return;
    }
    await _builderLayer.clear();
    if (!mounted || epoch != _detailEpoch || _builderActive || _detailActive) {
      return;
    }
    await _rides.setVisible(true);
    await _rides.setSelectionEnabled(true);
  }

  bool _detailContentChanged(DetailMapView? previous, DetailMapView next) {
    if (previous == null) return true;
    if (previous.routeColor != next.routeColor) return true;
    if (previous.selectedWaypoint != next.selectedWaypoint) return true;
    if (previous.waypoints.length != next.waypoints.length) return true;
    if (_focusKey(previous.focus) != _focusKey(next.focus)) return true;
    if (_lineKey(previous.fitLine) != _lineKey(next.fitLine)) return true;
    if (_boundsKey(previous.fitBounds) != _boundsKey(next.fitBounds)) {
      return true;
    }
    return _linesSignature(previous.lines) != _linesSignature(next.lines);
  }

  bool _detailCursorChanged(DetailMapView? previous, DetailMapView next) {
    final before = previous?.cursor;
    final after = next.cursor;
    if (before == null || after == null) return before != after;
    return before.lng != after.lng || before.lat != after.lat;
  }

  String _linesSignature(List<List<List<double>>> lines) {
    final parts = <String>[];
    for (final line in lines) {
      if (line.length < 2) continue;
      parts.add('${line.length}:${line.first[0]}:${line.last[1]}');
    }
    return parts.join('|');
  }

  String _boundsKey(DetailMapBounds? bounds) {
    if (bounds == null) return '';
    return '${bounds.minLng}:${bounds.minLat}:${bounds.maxLng}:${bounds.maxLat}';
  }

  String _lineKey(List<List<double>>? line) {
    if (line == null || line.length < 2) return '';
    return '${line.length}:${line.first[0]}:${line.last[1]}';
  }

  String _focusKey(List<double>? focus) {
    if (focus == null || focus.length < 2) return '';
    return '${focus[0].toStringAsFixed(5)},${focus[1].toStringAsFixed(5)}';
  }

  Future<void> _paintDetail(DetailMapView view) async {
    final paint = ++_detailPaint;
    final map = _map;
    if (map == null || !_detailActive) return;
    await _rides.setSelectionEnabled(false);
    await _rides.setVisible(false);
    await _builderLayer.attach(map);
    if (paint != _detailPaint || !_detailActive) return;
    await _builderLayer.paintDetail(
      lines: view.lines,
      waypoints: view.waypoints,
      selectedIndex: view.selectedWaypoint,
      lineColor: RideLineStyle.parse(view.routeColor).toARGB32(),
    );
    if (paint != _detailPaint || !_detailActive) return;
    await _moveDetailCursor(_detailView?.cursor ?? view.cursor);
  }

  /// Moves the distance dot and its readout. The route line stays as drawn.
  Future<void> _moveDetailCursor(RouteCursor? cursor) async {
    _cursorTarget = cursor;
    _builderCursor.value = cursor;
    if (_cursorBusy || !_detailActive) return;
    _cursorBusy = true;
    try {
      while (mounted && _detailActive) {
        final target = _cursorTarget;
        _cursorTarget = null;
        await _builderLayer.paintCursor(target);
        if (!mounted || !_detailActive) return;
        if (_cursorTarget != null) continue;
        await _syncBuilderCursorAnchor();
        if (_cursorTarget == null) break;
      }
    } finally {
      _cursorBusy = false;
      if (_cursorTarget != null && mounted && _detailActive) {
        unawaited(_moveDetailCursor(_cursorTarget));
      }
    }
  }

  void _frameDetail(DetailMapView view) {
    if (!mounted || !_detailActive) return;
    final focus = view.focus;
    final sheet = view.sheetHeight > 0
        ? view.sheetHeight
        : RouteBuilderSheet.peekHeight(context);
    if (focus != null && focus.length >= 2) {
      unawaited(
        _showFrame(sheet: sheet, focus: Position(focus[0], focus[1])),
      );
      return;
    }
    final travel = view.fitBounds;
    if (travel != null && (view.fitLine == null || view.fitLine!.length < 2)) {
      unawaited(
        _showFrame(
          sheet: sheet,
          positions: [
            Position(travel.minLng, travel.minLat),
            Position(travel.maxLng, travel.maxLat),
          ],
        ),
      );
      return;
    }
    final positions = <Position>[
      for (final point in (view.fitLine ?? const <List<double>>[]))
        if (point.length >= 2) Position(point[0], point[1]),
      if (view.fitLine == null || view.fitLine!.length < 2)
        for (final line in view.lines)
          for (final point in line)
            if (point.length >= 2) Position(point[0], point[1]),
    ];
    if (positions.length < 2) return;
    unawaited(_showFrame(sheet: sheet, positions: positions));
  }

  /// One camera for the open animation, the recenter button, and drawer drags.
  Future<void> _showFrame({
    required double sheet,
    List<Position>? positions,
    Position? focus,
    bool animate = true,
  }) async {
    _followPositions = positions;
    _followFocus = focus;
    _followBounds = positions == null ? null : _boundsFor(positions);
    _followReady = true;
    final generation = ++_fitGeneration;
    if (_viewport is! IdleViewportState) {
      setState(() => _viewport = const IdleViewportState());
      await Future<void>.delayed(Duration.zero);
    }
    if (!mounted || generation != _fitGeneration) return;
    final map = _map;
    if (map == null) return;
    try {
      final camera = _cameraForSheet(sheet);
      if (camera == null || !mounted || generation != _fitGeneration) return;
      if (animate) {
        await map.easeTo(camera, MapAnimationOptions(duration: 320));
      } else {
        await map.setCamera(camera);
      }
    } catch (_) {}
  }

  void _cancelFollow() {
    _fitGeneration++;
    _followReady = false;
    _followPositions = null;
    _followBounds = null;
    _followFocus = null;
    _followTarget = null;
  }

  Future<void> _queueFollow(double sheet) async {
    _followTarget = sheet;
    if (_followBusy || !_followReady) return;
    _followBusy = true;
    try {
      while (mounted && _followReady) {
        final target = _followTarget;
        _followTarget = null;
        if (target == null) break;
        await _applyFollow(target);
        if (_followTarget == null) break;
      }
    } finally {
      _followBusy = false;
      final pending = _followTarget;
      if (pending != null && _followReady && mounted) {
        unawaited(_queueFollow(pending));
      }
    }
  }

  Future<void> _applyFollow(double sheet) async {
    final map = _map;
    if (!mounted || map == null || !_followReady) return;
    final generation = _fitGeneration;
    try {
      await map.cancelCameraAnimation();
      final camera = _cameraForSheet(sheet);
      if (camera == null ||
          !mounted ||
          !_followReady ||
          generation != _fitGeneration) {
        return;
      }
      await map.setCamera(camera);
    } catch (_) {}
  }

  CameraOptions? _cameraForSheet(double sheet) {
    final padding = _sheetCameraPadding(sheet);
    final focus = _followFocus;
    if (focus != null) {
      return CameraOptions(
        center: Point(coordinates: focus),
        zoom: 14,
        bearing: 0,
        pitch: 0,
        padding: padding,
      );
    }
    final bounds = _followBounds;
    if (bounds == null) {
      final positions = _followPositions;
      if (positions == null || positions.isEmpty) return null;
      return CameraOptions(
        center: Point(coordinates: positions.first),
        zoom: 14,
        bearing: 0,
        pitch: 0,
        padding: padding,
      );
    }
    return _cameraFitting(bounds, padding);
  }

  /// Mercator fit of the bounds into the area above the drawer.
  ///
  /// Mapbox's bounds camera on the globe projection zooms long routes out and
  /// shifts them sideways. Rides and travels both use this placement.
  CameraOptions _cameraFitting(CoordinateBounds bounds, MbxEdgeInsets padding) {
    final size = MediaQuery.sizeOf(context);
    final width = (size.width - padding.left - padding.right).clamp(
      1.0,
      size.width,
    );
    final height = (size.height - padding.top - padding.bottom).clamp(
      1.0,
      size.height,
    );
    final fit = StoryMapTwoFingerCamera.fit(
      minLng: bounds.southwest.coordinates.lng.toDouble(),
      minLat: bounds.southwest.coordinates.lat.toDouble(),
      maxLng: bounds.northeast.coordinates.lng.toDouble(),
      maxLat: bounds.northeast.coordinates.lat.toDouble(),
      width: width,
      height: height,
      inset: 0,
    );
    return CameraOptions(
      center: Point(coordinates: Position(fit.lng, fit.lat)),
      zoom: fit.zoom,
      bearing: 0,
      pitch: 0,
      padding: padding,
    );
  }

  /// Status bar only. The profile row is hidden while a route is framed.
  double _routeFrameTop() => MediaQuery.paddingOf(context).top + 12;

  MbxEdgeInsets _sheetCameraPadding(double sheet) {
    final height = MediaQuery.sizeOf(context).height;
    final top = _routeFrameTop();
    final maxBottom = (height - top - 80).clamp(0.0, height);
    final bottom = (sheet + RouteBuilderSheet.fitGap).clamp(0.0, maxBottom);
    return MbxEdgeInsets(top: top, left: 48, bottom: bottom, right: 48);
  }

  CoordinateBounds? _boundsFor(List<Position> positions) {
    var minLng = positions.first.lng.toDouble();
    var maxLng = minLng;
    var minLat = positions.first.lat.toDouble();
    var maxLat = minLat;
    for (final point in positions.skip(1)) {
      final lng = point.lng.toDouble();
      final lat = point.lat.toDouble();
      if (lng < minLng) minLng = lng;
      if (lng > maxLng) maxLng = lng;
      if (lat < minLat) minLat = lat;
      if (lat > maxLat) maxLat = lat;
    }
    if ((maxLng - minLng).abs() < 1e-7 && (maxLat - minLat).abs() < 1e-7) {
      return null;
    }
    return CoordinateBounds(
      southwest: Point(coordinates: Position(minLng, minLat)),
      northeast: Point(coordinates: Position(maxLng, maxLat)),
      infiniteBounds: false,
    );
  }

  void _bindBuilderInteractions(MapboxMap map) {
    _unbindBuilderInteractions();
    map.addInteraction(
      TapInteraction.onMap(_onBuilderTap),
      interactionID: _builderTapId,
    );
    map.addInteraction(
      TapInteraction(
        FeaturesetDescriptor(layerId: circleLayerId),
        _onWaypointTap,
        radius: 28,
      ),
      interactionID: _builderPointTapId,
    );
    map.addInteraction(
      TapInteraction(
        FeaturesetDescriptor(layerId: labelLayerId),
        _onWaypointTap,
        radius: 28,
      ),
      interactionID: _builderLabelTapId,
    );
    map.addInteraction(
      LongTapInteraction(
        FeaturesetDescriptor(layerId: circleLayerId),
        _onWaypointLongTap,
        radius: 28,
      ),
      interactionID: _builderPointLongId,
    );
    map.addInteraction(
      LongTapInteraction(
        FeaturesetDescriptor(layerId: labelLayerId),
        _onWaypointLongTap,
        radius: 28,
      ),
      interactionID: _builderLabelLongId,
    );
  }

  void _unbindBuilderInteractions() {
    final map = _map;
    if (map == null) return;
    map.removeInteraction(_builderTapId);
    map.removeInteraction(_builderPointTapId);
    map.removeInteraction(_builderLabelTapId);
    map.removeInteraction(_builderPointLongId);
    map.removeInteraction(_builderLabelLongId);
  }

  void _onBuilderTap(MapContentGestureContext context) {
    final position = context.point.coordinates;
    final lat = position.lat.toDouble();
    final lng = position.lng.toDouble();
    final replacing = _replacingIndex;
    if (replacing != null) {
      _builder.replaceAt(replacing, lat: lat, lng: lng);
      _clearWaypointSelection();
      return;
    }
    _clearWaypointSelection();
    _builder.addTap(lat: lat, lng: lng);
  }

  void _onWaypointTap(
    TypedFeaturesetFeature<FeaturesetDescriptor> feature,
    MapContentGestureContext _,
  ) {
    final index = waypointIndexFromProperties(feature.properties);
    if (index == null || index < 0 || index >= _builder.waypoints.length) {
      return;
    }
    if (_replacingIndex != null) {
      setState(() => _replacingIndex = null);
    }
    _placeCursorOnWaypoint(index);
    if (_selectedWaypoint == index) {
      _clearWaypointSelection();
      return;
    }
    setState(() {
      _selectedWaypoint = index;
      _deleteAnchor = null;
    });
    unawaited(_builderLayer.paint(_builder, selectedIndex: index));
    unawaited(_syncDeleteAnchor());
  }

  void _onWaypointLongTap(
    TypedFeaturesetFeature<FeaturesetDescriptor> feature,
    MapContentGestureContext _,
  ) {
    final index = waypointIndexFromProperties(feature.properties);
    if (index == null || index < 0 || index >= _builder.waypoints.length) {
      return;
    }
    _placeCursorOnWaypoint(index);
    setState(() {
      _replacingIndex = index;
      _selectedWaypoint = index;
      _deleteAnchor = null;
    });
    unawaited(_builderLayer.paint(_builder, selectedIndex: index));
    unawaited(_syncDeleteAnchor());
  }

  void _selectWaypointFromSheet(int index) {
    setState(() {
      _replacingIndex = null;
      _selectedWaypoint = index;
      _deleteAnchor = null;
    });
    unawaited(_builderLayer.paint(_builder, selectedIndex: index));
    _placeCursorOnWaypoint(index);
    unawaited(_focusWaypoint(index));
    unawaited(_syncDeleteAnchor());
  }

  Future<void> _focusWaypoint(int index) async {
    final move = ++_cameraMove;
    final map = _map;
    if (map == null || !mounted) return;
    if (index < 0 || index >= _builder.waypoints.length) return;
    final point = _builder.waypoints[index];
    try {
      final camera = await map.getCameraState();
      if (!mounted || move != _cameraMove || _selectedWaypoint != index) {
        return;
      }
      final sheet = _builderSheetHeight.value;
      await map.flyTo(
        CameraOptions(
          center: Point(coordinates: Position(point.lng, point.lat)),
          zoom: camera.zoom,
          bearing: camera.bearing,
          pitch: camera.pitch,
          padding: MbxEdgeInsets(
            top: _routeFrameTop(),
            left: 32,
            bottom: sheet + 36,
            right: 32,
          ),
        ),
        MapAnimationOptions(duration: 450),
      );
    } catch (_) {}
  }

  void _clearWaypointSelection() {
    if (_selectedWaypoint == null &&
        _replacingIndex == null &&
        _deleteAnchor == null) {
      return;
    }
    if (!mounted) {
      _selectedWaypoint = null;
      _replacingIndex = null;
      _deleteAnchor = null;
      return;
    }
    setState(() {
      _selectedWaypoint = null;
      _replacingIndex = null;
      _deleteAnchor = null;
    });
    unawaited(_builderLayer.paint(_builder));
  }

  void _deleteSelectedWaypoint() {
    final index = _selectedWaypoint;
    if (index == null) return;
    _builder.removeAt(index);
    _clearWaypointSelection();
  }

  Future<void> _syncDeleteAnchor() async {
    final map = _map;
    final index = _selectedWaypoint;
    if (map == null || index == null) return;
    if (index >= _builder.waypoints.length) return;
    final point = _builder.waypoints[index];
    try {
      final pixel = await map.pixelForCoordinate(
        Point(coordinates: Position(point.lng, point.lat)),
      );
      if (!mounted || _selectedWaypoint != index) return;
      setState(() => _deleteAnchor = Offset(pixel.x, pixel.y));
    } catch (_) {}
  }

  void _onCameraChanged(CameraChangedEventData _) {
    if (_selectedWaypoint != null) {
      unawaited(_syncDeleteAnchor());
    }
    if (_builderActive && _builderCursor.value != null) {
      unawaited(_syncBuilderCursorAnchor());
    } else if (_detailActive && _builderCursor.value != null) {
      unawaited(_syncBuilderCursorAnchor());
    }
  }

  void _clearBuilderCursor() {
    if (_builderCursor.value != null) _builderCursor.value = null;
    if (_builderCursorAnchor.value != null) _builderCursorAnchor.value = null;
    unawaited(_builderLayer.paintCursor(null));
  }

  void _placeCursorOnWaypoint(int index) {
    if (index < 0 || index >= _builder.waypoints.length) return;
    final point = _builder.waypoints[index];
    final along = RouteAlong.fromLngLats(_builder.coordinates);
    if (along == null) return;
    final next = along.cursorForLngLat(
      point.lng,
      point.lat,
      _builder.elevationProfile,
    );
    _builderCursor.value = next;
    unawaited(_builderLayer.paintCursor(next));
    unawaited(_syncBuilderCursorAnchor());
  }

  void _setBuilderCursorFromElevation(double distanceM) {
    final along = RouteAlong.fromLngLats(_builder.coordinates);
    if (along == null) return;
    final next = along.cursorForProfileDistance(
      distanceM,
      _builder.elevationProfile,
    );
    if (next == null) return;
    _builderCursor.value = next;
    unawaited(_builderLayer.paintCursor(next));
    unawaited(_syncBuilderCursorAnchor());
  }

  Future<void> _syncBuilderCursorAnchor() async {
    final map = _map;
    final cursor = _builderCursor.value;
    if (map == null || cursor == null) {
      if (_builderCursorAnchor.value != null) {
        _builderCursorAnchor.value = null;
      }
      return;
    }
    try {
      final pixel = await map.pixelForCoordinate(
        Point(coordinates: Position(cursor.lng, cursor.lat)),
      );
      if (!mounted || _builderCursor.value == null) return;
      _builderCursorAnchor.value = Offset(pixel.x, pixel.y);
    } catch (_) {}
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
    if (_builderActive ||
        _builder.waypoints.isNotEmpty ||
        _builder.coordinates.isNotEmpty) {
      stopBuilder();
    }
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
    List<List<double>>? fallback,
    MbxEdgeInsets? padding,
    int? move,
  }) async {
    final generation = move ?? ++_cameraMove;
    final map = _map;
    if (map == null) return;
    final points = _fitPoints(
      id,
      minLat: minLat,
      maxLat: maxLat,
      minLng: minLng,
      maxLng: maxLng,
      fallback: fallback,
    );
    if (points.isEmpty) return;
    try {
      final insets =
          padding ??
          MbxEdgeInsets(
            top: MapChromeInsets.topRowHeight + 28,
            left: 48,
            bottom: MapChromeInsets.bottomRowHeight + 96,
            right: 48,
          );
      final camera = await map.cameraForCoordinatesPadding(
        points,
        CameraOptions(bearing: 0, pitch: 0, padding: insets),
        insets,
        MapConfig.maxZoom,
        null,
      );
      if (!mounted || generation != _cameraMove) return;
      await map.flyTo(camera, MapAnimationOptions(duration: 450));
    } catch (_) {}
  }

  List<Point> _fitPoints(
    String id, {
    double? minLat,
    double? maxLat,
    double? minLng,
    double? maxLng,
    List<List<double>>? fallback,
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
    final coords = _rides.lineCoordinates(id) ?? fallback;
    if (coords == null || coords.length < 2) return const [];
    return [
      for (final pair in coords) Point(coordinates: Position(pair[0], pair[1])),
    ];
  }

  Future<void> _onMapCreated(MapboxMap map) async {
    _map = map;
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
      await map.compass.updateSettings(CompassSettings(enabled: false));
      await map.logo.updateSettings(LogoSettings(enabled: false));
      await map.attribution.updateSettings(AttributionSettings(enabled: false));
    } catch (_) {
      // Ornaments are best-effort.
    }
    await _syncScaleBar();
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
    unawaited(_syncScaleBar());
  }

  Future<void> _onStyleLoaded(StyleLoadedEventData _) async {
    if (!mounted) return;
    await _applyBasemapConfig(Theme.of(context).brightness);
    await _rides.attach(_map!);
    if (_builderActive) {
      await _enableBuilderOnMap();
    } else if (_detailActive && _detailView != null) {
      await _paintDetail(_detailView!);
      _frameDetail(_detailView!);
    }
    if (mounted) {
      setState(() => _styleReady = true);
    }
  }

  void _onMapSettingsChanged() {
    if (!_styleReady || !mounted) return;
    unawaited(_applyBasemapConfig(Theme.of(context).brightness));
  }

  Future<void> _refreshBasemap() async {
    if (!_styleReady || !mounted) return;
    await _applyBasemapConfig(Theme.of(context).brightness);
    if (!mounted || _builderActive) return;
    final view = _detailView;
    if (_detailActive && view != null) _frameDetail(view);
  }

  Future<void> _applyBasemapConfig(Brightness brightness) async {
    final map = _map;
    if (map == null) return;
    _appliedBrightness = brightness;
    try {
      await MapboxBasemapConfig.apply(
        map,
        brightness: brightness,
        showPlaceLabels:
            _framedMap || MapSettingsStore.instance.showPlaceLabels,
        showMapLabels: _framedMap,
      );
    } catch (_) {
      // Standard import config is optional.
    }
  }

  bool get _framedMap => _builderActive || _detailActive;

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
      final floor = _builderActive
          ? MapConfig.builderLocationZoom
          : MapConfig.locationZoom;
      final zoom = currentZoom < floor ? floor : currentZoom;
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
      AppBanner.show(context, error.message);
    } catch (_) {
      if (!mounted) return;
      AppBanner.show(context, 'Could not get current location');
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
          onCameraChangeListener: _onCameraChanged,
        ),
        if (_selectedRide != null && widget.showControls && !_builderActive)
          ActivityInfoOverlay(
            ride: _selectedRide!,
            onOpen: () {
              final ride = _selectedRide;
              if (ride == null) return;
              TrackDetailRequest.show(
                ActivityListItem(
                  ride: ride,
                  preview: _overlayPreview,
                  routeColor: _overlayRouteColor,
                ),
                isRoute: ride.provider == 'route',
              );
            },
          ),
        if (_builderActive &&
            _selectedWaypoint != null &&
            _deleteAnchor != null)
          RouteBuilderWaypointDelete(
            key: const ValueKey('route-builder-delete-waypoint'),
            anchor: _deleteAnchor!,
            onPressed: _deleteSelectedWaypoint,
          ),
        if (_builderActive && _replacingIndex != null)
          Positioned(
            top: MapChromeInsets.profileHudBottom(context) + 8,
            left: 24,
            right: 24,
            child: IgnorePointer(
              child: Text(
                'Tap the map to move this waypoint',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: MapChromeTheme.cream,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  shadows: const [
                    Shadow(blurRadius: 6, color: Color(0xCC000000)),
                  ],
                ),
              ),
            ),
          ),
        if (_builderActive || _detailActive)
          Positioned.fill(
            child: IgnorePointer(
              child: ListenableBuilder(
                listenable: Listenable.merge([
                  _builderCursor,
                  _builderCursorAnchor,
                ]),
                builder: (context, _) {
                  final cursor = _builderCursor.value;
                  final anchor = _builderCursorAnchor.value;
                  if (cursor == null || anchor == null) {
                    return const SizedBox.shrink();
                  }
                  final size = MediaQuery.sizeOf(context);
                  return Stack(
                    children: RouteCursorReadout.atScreen(
                      cursor: cursor,
                      screen: anchor,
                      width: size.width,
                      height: size.height,
                    ),
                  );
                },
              ),
            ),
          ),
        if (_builderActive)
          RouteBuilderSheet(
            controller: _builder,
            cursor: _builderCursor,
            onCursor: _setBuilderCursorFromElevation,
            selectedWaypoint: _selectedWaypoint,
            onWaypointSelected: _selectWaypointFromSheet,
            onHeightChanged: (height) {
              if (_builderSheetHeight.value == height) return;
              _builderSheetHeight.value = height;
            },
          ),
        if (_builderActive)
          ListenableBuilder(
            listenable: _builderSheetHeight,
            builder: (context, _) {
              final opacity = _builderChromeOpacity(context);
              final faded = opacity.clamp(0.0, 1.0);
              return Stack(
                children: [
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    child: IgnorePointer(
                      ignoring: opacity <= 0,
                      child: Opacity(
                        opacity: faded,
                        child: SafeArea(
                          bottom: false,
                          child: Padding(
                            padding: const EdgeInsets.only(left: 12),
                            child: SizedBox(
                              height: MapChromeInsets.topRowHeight,
                              child: Align(
                                alignment: Alignment.centerLeft,
                                child: ChromeFab(
                                  tooltip: 'Settings',
                                  heroTag: 'builder_settings',
                                  onPressed: () => unawaited(
                                    RouteBuilderSettingsSheet.show(
                                      context,
                                      _builder,
                                    ),
                                  ),
                                  child: const Icon(Icons.tune_rounded),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    top: MapChromeInsets.dismissTop(context),
                    right: MapChromeInsets.dismissRight,
                    child: IgnorePointer(
                      ignoring: opacity <= 0,
                      child: Opacity(
                        opacity: faded,
                        child: ChromeFab(
                          tooltip: 'Close',
                          heroTag: 'builder_dismiss',
                          onPressed: stopBuilder,
                          child: const Icon(Icons.close_rounded),
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        if (_builderActive || widget.showControls)
          ListenableBuilder(
            listenable: Listenable.merge([
              _filters,
              _builder,
              _builderSheetHeight,
            ]),
            builder: (context, _) {
              final sheetHeight = _builderSheetExtent(context);
              return MapControlButtons(
                opacity: _builderChromeOpacity(context),
                onCenterLocation: _builderActive && _builder.canPreview
                    ? () => _fitBuilderRoute()
                    : _centerOnLocation,
                locationBusy: _builderActive && _builder.canPreview
                    ? false
                    : _centeringLocation,
                centerIcon: _builderActive && _builder.canPreview
                    ? Icons.visibility_rounded
                    : Icons.my_location,
                centerTooltip: _builderActive && _builder.canPreview
                    ? 'Center route'
                    : 'Center on my location',
                filterActive: _filters.filter.hasActiveFilters,
                bottom: _builderActive
                    ? MapChromeInsets.builderFabBottom(
                        context,
                        sheetHeight: sheetHeight,
                      )
                    : null,
                onFilter: _builderActive
                    ? null
                    : () => RidesFilterDrawer.show(context),
                actions: [
                  if (_builderActive) ...[
                    ChromeFab(
                      heroTag: 'builder_undo',
                      tooltip: 'Undo',
                      tone: ChromeFabTone.warm,
                      onPressed: _builder.canUndo ? _builder.undo : null,
                      child: const Icon(Icons.undo_rounded),
                    ),
                    if (_builder.hasStart)
                      ChromeFab(
                        heroTag: 'builder_reset',
                        tooltip: 'Reset',
                        tone: ChromeFabTone.warm,
                        onPressed: () => unawaited(_resetBuilder()),
                        child: const Icon(Icons.restart_alt_rounded),
                      ),
                    ChromeFab(
                      heroTag: 'builder_save',
                      tooltip: 'Save',
                      tone: ChromeFabTone.warm,
                      onPressed: _builder.canSave && !_savingRoute
                          ? () => unawaited(_saveBuilder())
                          : null,
                      child: const Icon(Icons.check_rounded),
                    ),
                  ],
                ],
              );
            },
          ),
      ],
    );
  }
}
