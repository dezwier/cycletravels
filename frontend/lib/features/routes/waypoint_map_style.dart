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

  static const quietFill = Color(0xFF8E8E8E);
  static const quietFillHex = '#8E8E8E';
  static const quietStrokeHex = '#F7F7F7';
  static const selectedStrokeHex = '#F2F7F4';

  /// A selected via, or either end. Ends stay marked even when nothing is selected.
  static const emphasized = [
    'any',
    [
      '==',
      ['get', 'sel'],
      1,
    ],
    [
      '!=',
      ['get', 'role'],
      'via',
    ],
  ];

  /// Numbers only on the selected via point.
  static const viaFilter = [
    'all',
    [
      '==',
      ['get', 'role'],
      'via',
    ],
    [
      '==',
      ['get', 'sel'],
      1,
    ],
  ];

  /// Start and finish icons on the first and last points.
  static const endsFilter = [
    '!=',
    ['get', 'role'],
    'via',
  ];

  static List<Object> circleRadiusExpression = [
    'case',
    emphasized,
    11,
    5,
  ];

  static List<Object> circleStrokeWidthExpression = [
    'case',
    emphasized,
    2,
    1,
  ];

  static List<Object> circleColorExpression(String selectedHex) => [
    'case',
    emphasized,
    selectedHex,
    quietFillHex,
  ];

  static List<Object> circleStrokeColorExpression = [
    'case',
    emphasized,
    selectedStrokeHex,
    quietStrokeHex,
  ];

  static CircleLayer circles({
    required String id,
    required String sourceId,
    required String selectedColorHex,
  }) {
    return CircleLayer(
      id: id,
      sourceId: sourceId,
      slot: LayerSlot.TOP,
      circleRadiusExpression: circleRadiusExpression,
      circleColorExpression: circleColorExpression(selectedColorHex),
      circleStrokeWidthExpression: circleStrokeWidthExpression,
      circleStrokeColorExpression: circleStrokeColorExpression,
      circleEmissiveStrength: 1,
      circleSortKeyExpression: ['get', 'sel'],
    );
  }

  static String colorHex(Color color) {
    final rgb = color.toARGB32() & 0xFFFFFF;
    return '#${rgb.toRadixString(16).padLeft(6, '0').toUpperCase()}';
  }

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

  static String pointsGeoJson(
    List<RouteWaypoint> waypoints, {
    int? selectedIndex,
    bool endsOnly = false,
  }) {
    if (waypoints.isEmpty) return emptyGeoJson;
    return jsonEncode({
      'type': 'FeatureCollection',
      'features': [
        for (var i = 0; i < waypoints.length; i++)
          if (!endsOnly ||
              i == selectedIndex ||
              waypointRole(i, waypoints.length) != 'via')
            {
              'type': 'Feature',
              'properties': {
                'i': i,
                'n': i + 1,
                'role': waypointRole(i, waypoints.length),
                'sel': i == selectedIndex ? 1 : 0,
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
