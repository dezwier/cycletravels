import 'dart:convert';
import 'dart:js_interop';
import 'dart:ui_web' as ui_web;

import 'package:flutter/material.dart';
import 'package:web/web.dart' as web;

import '../core/config/map_config.dart';
import '../features/map/map_ride_info.dart';
import 'package:lfd_ui/lfd_ui.dart';

@JS('cycleRideMap.create')
external void _create(
  web.HTMLElement container,
  String token,
  JSFunction onRide,
  JSFunction onEmpty,
);

@JS('cycleRideMap.setRides')
external void _setRides(String geojson);

@JS('cycleRideMap.setTravel')
external void _setTravel(String? id);

@JS('cycleRideMap.select')
external void _select(String? id);

@JS('cycleRideMap.fit')
external void _fit(String bounds, num leftPadding);

const _viewType = 'cycle-ride-map';

/// The full-screen ride map: Mapbox GL JS (web/ride_map.js) in a platform view.
class RideMapController {
  bool _created = false;
  String _geojson = '{"type":"FeatureCollection","features":[]}';
  String? _travelId;
  String? _selectedId;

  void setRides(Map<String, dynamic> collection) {
    _geojson = jsonEncode(collection);
    if (_created) _setRides(_geojson);
  }

  void setTravel(String? id) {
    _travelId = id;
    if (_created) _setTravel(id);
  }

  void select(String? id) {
    _selectedId = id;
    if (_created) _select(id);
  }

  /// [bounds] is [minLng, minLat, maxLng, maxLat].
  void fit(List<double> bounds, {double leftPadding = 0}) {
    if (_created) _fit(jsonEncode(bounds), leftPadding);
  }

  void _attach(
    web.HTMLElement container,
    ValueChanged<MapRideInfo> onRide,
    VoidCallback onEmpty,
  ) {
    _create(
      container,
      MapConfig.mapboxAccessToken,
      ((JSString props) {
        final raw = jsonDecode(props.toDart);
        if (raw is Map) {
          onRide(MapRideInfo.fromProperties(Map<String, Object?>.from(raw)));
        }
      }).toJS,
      onEmpty.toJS,
    );
    _created = true;
    _setRides(_geojson);
    _setTravel(_travelId);
    _select(_selectedId);
  }
}

class RideMapView extends StatefulWidget {
  const RideMapView({
    super.key,
    required this.controller,
    required this.onRide,
    required this.onEmpty,
  });

  final RideMapController controller;
  final ValueChanged<MapRideInfo> onRide;
  final VoidCallback onEmpty;

  @override
  State<RideMapView> createState() => _RideMapViewState();
}

class _RideMapViewState extends State<RideMapView> {
  static bool _registered = false;
  static web.HTMLDivElement? _container;

  @override
  void initState() {
    super.initState();
    if (!_registered) {
      _registered = true;
      ui_web.platformViewRegistry.registerViewFactory(_viewType, (int _) {
        final div = web.document.createElement('div') as web.HTMLDivElement;
        div.style
          ..width = '100%'
          ..height = '100%';
        _container = div;
        return div;
      });
    }
  }

  void _created(int _) {
    final container = _container;
    if (container == null) return;
    widget.controller._attach(
      container,
      (ride) => widget.onRide(ride),
      () => widget.onEmpty(),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!MapConfig.hasMapboxAccessToken) {
      return const Center(child: Text('Mapbox token missing (MAPBOX_ACCESS_TOKEN).'));
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        // Under the map while Mapbox loads its style.
        const PulsePlaceholder.map(),
        HtmlElementView(viewType: _viewType, onPlatformViewCreated: _created),
      ],
    );
  }
}
