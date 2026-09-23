import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../shared/services/route_builder_api_service.dart';
import 'waypoint_geocode.dart';
import 'waypoint_insert.dart';

class TrackBuilderSeed {
  const TrackBuilderSeed({
    required this.waypoints,
    this.coordinates = const [],
    this.elevationProfile = const [],
    this.surfaceMix = const [],
    this.routeId,
    this.title,
    this.surface,
    this.directness,
    this.elevation,
    this.distanceM,
    this.elevationM,
    this.elevationLossM,
    this.durationS,
  });

  final List<RouteWaypoint> waypoints;

  /// Saved track. When present, edit shows this line until the user changes
  /// a waypoint or a routing preference.
  final List<List<double>> coordinates;
  final List<ElevationSample> elevationProfile;
  final List<SurfaceShare> surfaceMix;
  final String? routeId;
  final String? title;
  final double? surface;
  final double? directness;
  final double? elevation;
  final double? distanceM;
  final double? elevationM;
  final double? elevationLossM;
  final int? durationS;
}

typedef RoutePreviewFn = Future<RoutePreview> Function({
  required List<List<double>> points,
  double? surface,
  double? directness,
  double? elevation,
});

class RouteBuilderController extends ChangeNotifier {
  RouteBuilderController({
    RoutePreviewFn? preview,
    ReverseGeocodeFn? geocode,
    this.debounce = const Duration(milliseconds: 400),
  }) : _preview = preview ?? _defaultPreview,
       _geocode = geocode ?? reverseGeocodeAddress;

  final Duration debounce;
  final RoutePreviewFn _preview;
  final ReverseGeocodeFn _geocode;

  static Future<RoutePreview> _defaultPreview({
    required List<List<double>> points,
    double? surface,
    double? directness,
    double? elevation,
  }) {
    return RouteBuilderApiService().preview(
      points: points,
      surface: surface,
      directness: directness,
      elevation: elevation,
    );
  }

  final List<RouteWaypoint> waypoints = [];
  final List<List<RouteWaypoint>> _history = [];
  List<List<double>> coordinates = const [];
  List<double>? elevations;
  List<ElevationSample> elevationProfile = const [];
  List<SurfaceShare> surfaceMix = const [];
  String? editingRouteId;
  double? distanceM;
  double? elevationM;
  double? elevationLossM;
  int? durationS;
  double? surface;
  double? directness;
  double? elevation;
  bool loading = false;
  String? error;

  Timer? _debounce;
  int _generation = 0;
  int _nextWaypointId = 1;
  bool _alive = true;

  bool get hasStart => waypoints.isNotEmpty;
  bool get canPreview => waypoints.length >= 2;
  bool get canUndo => _history.isNotEmpty;
  bool get canSave => canPreview && coordinates.length >= 2 && !loading;
  bool get hasPreviewData => coordinates.length >= 2;

  void addTap({required double lat, required double lng}) {
    if (waypoints.length >= maxRouteWaypoints) {
      error = 'Maximum $maxRouteWaypoints waypoints';
      notifyListeners();
      return;
    }
    _pushHistory();
    final point = RouteWaypoint(lat: lat, lng: lng, id: _nextWaypointId++);
    if (waypoints.isEmpty) {
      waypoints.add(point);
      error = null;
      _lookupAddress(point);
      notifyListeners();
      return;
    }
    final index = cheapestInsertIndex(waypoints, point);
    waypoints.insert(index, point);
    error = null;
    _lookupAddress(point);
    _armPreview();
    notifyListeners();
  }

  void reorder(int oldIndex, int newIndex) {
    if (oldIndex < 0 || oldIndex >= waypoints.length) return;
    var dest = newIndex;
    if (dest > oldIndex) dest -= 1;
    if (dest < 0 || dest >= waypoints.length) return;
    _pushHistory();
    final item = waypoints.removeAt(oldIndex);
    waypoints.insert(dest, item);
    _armPreview();
    notifyListeners();
  }

  void removeAt(int index) {
    if (index < 0 || index >= waypoints.length) return;
    _pushHistory();
    waypoints.removeAt(index);
    if (!canPreview) {
      _debounce?.cancel();
      _generation++;
      _resetPreviewStats();
      notifyListeners();
      return;
    }
    _armPreview();
    notifyListeners();
  }

  void replaceAt(int index, {required double lat, required double lng}) {
    if (index < 0 || index >= waypoints.length) return;
    _pushHistory();
    final point = RouteWaypoint(
      lat: lat,
      lng: lng,
      id: waypoints[index].id,
    );
    waypoints[index] = point;
    error = null;
    _lookupAddress(point);
    _armPreview();
    notifyListeners();
  }

  void undo() {
    if (_history.isEmpty) return;
    final snapshot = _history.removeLast();
    waypoints
      ..clear()
      ..addAll(snapshot);
    error = null;
    if (!canPreview) {
      _debounce?.cancel();
      _generation++;
      _resetPreviewStats();
      notifyListeners();
      return;
    }
    _armPreview();
    notifyListeners();
  }

  void setSurface(double? value) {
    surface = value;
    _armPreview();
    notifyListeners();
  }

  void setDirectness(double? value) {
    directness = value;
    _armPreview();
    notifyListeners();
  }

  void setElevation(double? value) {
    elevation = value;
    _armPreview();
    notifyListeners();
  }

  void clear() {
    _debounce?.cancel();
    _generation++;
    _history.clear();
    waypoints.clear();
    surface = null;
    directness = null;
    elevation = null;
    editingRouteId = null;
    _resetPreviewStats();
    notifyListeners();
  }

  void loadSeed(TrackBuilderSeed seed) {
    _debounce?.cancel();
    _generation++;
    _history.clear();
    waypoints
      ..clear()
      ..addAll([
        for (final point in seed.waypoints)
          RouteWaypoint(
            lat: point.lat,
            lng: point.lng,
            address:
                point.address ??
                coordinateLabel(lat: point.lat, lng: point.lng),
            id: _nextWaypointId++,
          ),
      ]);
    for (final point in List<RouteWaypoint>.from(waypoints)) {
      _lookupAddress(point);
    }
    surface = seed.surface;
    directness = seed.directness;
    elevation = seed.elevation;
    editingRouteId = seed.routeId;
    error = null;
    final savedLine = [
      for (final point in seed.coordinates)
        if (point.length >= 2) List<double>.from(point),
    ];
    if (savedLine.length >= 2) {
      coordinates = savedLine;
      elevations = null;
      elevationProfile = List<ElevationSample>.from(seed.elevationProfile);
      surfaceMix = List<SurfaceShare>.from(seed.surfaceMix);
      distanceM = seed.distanceM;
      elevationM = seed.elevationM;
      elevationLossM = seed.elevationLossM;
      durationS = seed.durationS;
      loading = false;
      notifyListeners();
      return;
    }
    if (!canPreview) {
      _resetPreviewStats();
      notifyListeners();
      return;
    }
    _armPreview();
    notifyListeners();
  }

  void _pushHistory() {
    _history.add([
      for (final point in waypoints)
        RouteWaypoint(
          lat: point.lat,
          lng: point.lng,
          address: point.address,
          id: point.id,
        ),
    ]);
  }

  void _resetPreviewStats() {
    coordinates = const [];
    elevations = null;
    elevationProfile = const [];
    surfaceMix = const [];
    distanceM = null;
    elevationM = null;
    elevationLossM = null;
    durationS = null;
    loading = false;
    error = null;
  }

  void _armPreview() {
    if (!canPreview) return;
    _debounce?.cancel();
    if (!hasPreviewData) {
      loading = true;
      error = null;
    }
    _debounce = Timer(debounce, _previewNow);
  }

  Future<void> _previewNow() async {
    if (!canPreview) return;
    final gen = ++_generation;
    final showLoading = !hasPreviewData;
    if (showLoading && !loading) {
      loading = true;
      error = null;
      notifyListeners();
    }
    try {
      final result = await _preview(
        points: [for (final point in waypoints) point.lngLat],
        surface: surface,
        directness: directness,
        elevation: elevation,
      );
      if (gen != _generation) return;
      coordinates = result.coordinates;
      elevations = result.elevations;
      elevationProfile = result.elevationProfile;
      surfaceMix = result.surfaceMix;
      distanceM = result.distanceM;
      elevationM = result.elevationM;
      elevationLossM = result.elevationLossM;
      durationS = result.durationS;
      loading = false;
      notifyListeners();
    } catch (e) {
      if (gen != _generation) return;
      loading = false;
      var message = e.toString();
      if (message.startsWith('Exception: ')) {
        message = message.substring('Exception: '.length);
      }
      error = message;
      notifyListeners();
    }
  }

  Future<void> _lookupAddress(RouteWaypoint point) async {
    String? label;
    try {
      label = await _geocode(lat: point.lat, lng: point.lng);
    } catch (_) {
      label = null;
    }
    if (!_alive) return;
    final index = waypoints.indexWhere((item) => item.id == point.id);
    if (index < 0) return;
    final current = waypoints[index];
    if (current.lat != point.lat || current.lng != point.lng) return;
    waypoints[index] = current.copyWith(
      address: label ?? coordinateLabel(lat: point.lat, lng: point.lng),
    );
    notifyListeners();
  }

  @override
  void dispose() {
    _alive = false;
    _debounce?.cancel();
    super.dispose();
  }
}
