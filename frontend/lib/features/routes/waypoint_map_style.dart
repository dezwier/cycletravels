import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart';

import '../map/ride_line_style.dart';
import 'waypoint_insert.dart';

/// Start / finish symbols drawn on numbered waypoint circles.
class WaypointMapStyle {
  WaypointMapStyle._();

  static const startImageId = 'ct-waypoint-start';
  static const finishImageId = 'ct-waypoint-finish';
  static const emptyGeoJson = '{"type":"FeatureCollection","features":[]}';

  static const viaFilter = [
    '==',
    ['get', 'role'],
    'via',
  ];

  static const endsFilter = [
    '!=',
    ['get', 'role'],
    'via',
  ];

  static List<Object> iconImageExpression = [
    'match',
    ['get', 'role'],
    'start',
    startImageId,
    'finish',
    finishImageId,
    '',
  ];

  static Future<void> ensureImages(MapboxMap map) async {
    try {
      if (!await map.style.hasStyleImage(startImageId)) {
        final image = await _raster(Icons.flag_rounded);
        await map.style.addStyleImage(
          startImageId,
          3,
          image,
          false,
          [],
          [],
          null,
        );
      }
      if (!await map.style.hasStyleImage(finishImageId)) {
        final image = await _raster(Icons.sports_score_rounded);
        await map.style.addStyleImage(
          finishImageId,
          3,
          image,
          false,
          [],
          [],
          null,
        );
      }
    } catch (_) {}
  }

  static Future<void> upsertIconLayer(
    MapboxMap map, {
    required String id,
    required String sourceId,
  }) async {
    final layer = SymbolLayer(
      id: id,
      sourceId: sourceId,
      slot: LayerSlot.TOP,
      filter: endsFilter,
      iconImageExpression: iconImageExpression,
      iconSize: 0.85,
      iconAllowOverlap: true,
      iconIgnorePlacement: true,
      iconAnchor: IconAnchor.CENTER,
    );
    if (await map.style.styleLayerExists(id)) {
      await map.style.updateLayer(layer);
    } else {
      await map.style.addLayer(layer);
    }
  }

  static String pointsGeoJson(List<RouteWaypoint> waypoints) {
    if (waypoints.isEmpty) return emptyGeoJson;
    return jsonEncode({
      'type': 'FeatureCollection',
      'features': [
        for (var i = 0; i < waypoints.length; i++)
          {
            'type': 'Feature',
            'properties': {
              'i': i,
              'n': i + 1,
              'role': waypointRole(i, waypoints.length),
            },
            'geometry': {'type': 'Point', 'coordinates': waypoints[i].lngLat},
          },
      ],
    });
  }

  static Future<MbxImage> _raster(IconData icon) async {
    const logical = 18.0;
    const pixelRatio = 3.0;
    final size = (logical * pixelRatio).round();
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final painter = TextPainter(textDirection: TextDirection.ltr)
      ..text = TextSpan(
        text: String.fromCharCode(icon.codePoint),
        style: TextStyle(
          fontSize: size * 0.9,
          fontFamily: icon.fontFamily,
          package: icon.fontPackage,
          color: RideLineStyle.borderColor,
        ),
      )
      ..layout();
    painter.paint(
      canvas,
      Offset((size - painter.width) / 2, (size - painter.height) / 2),
    );
    final image = await recorder.endRecording().toImage(size, size);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    return MbxImage(
      width: size,
      height: size,
      data: bytes!.buffer.asUint8List(),
    );
  }
}
