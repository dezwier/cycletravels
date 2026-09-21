import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../shared/services/route_builder_api_service.dart';
import 'waypoint_insert.dart';

typedef RoutePreviewFn =
    Future<RoutePreview> Function({
      required List<List<double>> points,
      double? surface,
      double? directness,
      double? elevation,
    });

class RouteBuilderController extends ChangeNotifier {
  RouteBuilderController({
    RoutePreviewFn? preview,
    this.debounce = const Duration(milliseconds: 400),
  }) : _preview = preview ?? _defaultPreview;

  final Duration debounce;
  final RoutePreviewFn _preview;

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
  List<List<double>> coordinates = const [];
  double? distanceM;
  double? elevationM;
  double? surface;
  double? directness;
  double? elevation;
  bool loading = false;
  String? error;

  Timer? _debounce;
  int _generation = 0;

  bool get hasStart => waypoints.isNotEmpty;
  bool get canPreview => waypoints.length >= 2;

  void addTap({required double lat, required double lng}) {
    if (waypoints.length >= maxRouteWaypoints) {
      error = 'Maximum $maxRouteWaypoints waypoints';
      notifyListeners();
      return;
    }
    final point = RouteWaypoint(lat: lat, lng: lng);
    if (waypoints.isEmpty) {
      waypoints.add(point);
      error = null;
      notifyListeners();
      return;
    }
    final index = cheapestInsertIndex(waypoints, point);
    waypoints.insert(index, point);
    error = null;
    notifyListeners();
    _schedulePreview();
  }

  void reorder(int oldIndex, int newIndex) {
    if (oldIndex < 0 || oldIndex >= waypoints.length) return;
    var dest = newIndex;
    if (dest > oldIndex) dest -= 1;
    if (dest < 0 || dest >= waypoints.length) return;
    final item = waypoints.removeAt(oldIndex);
    waypoints.insert(dest, item);
    notifyListeners();
    _schedulePreview();
  }

  void removeAt(int index) {
    if (index < 0 || index >= waypoints.length) return;
    waypoints.removeAt(index);
    if (!canPreview) {
      _debounce?.cancel();
      _generation++;
      coordinates = const [];
      distanceM = null;
      elevationM = null;
      loading = false;
      error = null;
      notifyListeners();
      return;
    }
    notifyListeners();
    _schedulePreview();
  }

  void replaceAt(int index, {required double lat, required double lng}) {
    if (index < 0 || index >= waypoints.length) return;
    waypoints[index] = RouteWaypoint(lat: lat, lng: lng);
    error = null;
    notifyListeners();
    _schedulePreview();
  }

  void setSurface(double? value) {
    surface = value;
    notifyListeners();
    _schedulePreview();
  }

  void setDirectness(double? value) {
    directness = value;
    notifyListeners();
    _schedulePreview();
  }

  void setElevation(double? value) {
    elevation = value;
    notifyListeners();
    _schedulePreview();
  }

  void clear() {
    _debounce?.cancel();
    _generation++;
    waypoints.clear();
    coordinates = const [];
    distanceM = null;
    elevationM = null;
    loading = false;
    error = null;
    notifyListeners();
  }

  void _schedulePreview() {
    if (!canPreview) return;
    _debounce?.cancel();
    _debounce = Timer(debounce, _previewNow);
  }

  Future<void> _previewNow() async {
    if (!canPreview) return;
    final gen = ++_generation;
    loading = true;
    error = null;
    notifyListeners();
    try {
      final result = await _preview(
        points: [for (final point in waypoints) point.lngLat],
        surface: surface,
        directness: directness,
        elevation: elevation,
      );
      if (gen != _generation) return;
      coordinates = result.coordinates;
      distanceM = result.distanceM;
      elevationM = result.elevationM;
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

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }
}
