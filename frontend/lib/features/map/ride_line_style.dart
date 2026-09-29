import 'package:flutter/material.dart';

import '../../core/themes/app_theme.dart';
import 'ride_geojson_cache.dart';

/// Shared ride polyline styling for the main map and story preview maps.
class RideLineStyle {
  RideLineStyle._();

  static const String defaultColorHex = '#5E8B73';
  static const Color defaultColor = AppTheme.darkGreen;
  static const Color borderColor = Color(0xFFF2F7F4);
  static const double lineWidth = 3.5;
  static const double selectedLineWidth = 7.0;

  /// Hairline around the stroke. Not latitude-scaled — a scaled border
  /// blooms into a thick white halo when the globe is zoomed out.
  static const double lineBorderWidth = 0.35;
  static const double selectedLineBorderWidth = 0.5;

  /// Douglas-Peucker tolerance in tile pixels. The SDK default (0.375) chops
  /// tight bends. Exactly 0 skips tiling on this Mapbox build, so the line
  /// never appears.
  static const double geoJsonTolerance = 0.05;
  static const double lineOpacity = 0.92;
  static const double dimmedLineOpacity = 0.4;

  static Color parse(String? hex) {
    final raw = hex?.trim().replaceFirst('#', '') ?? '';
    if (raw.isEmpty) return defaultColor;
    final parsed = int.tryParse(raw.length == 6 ? 'FF$raw' : raw, radix: 16);
    if (parsed == null) return defaultColor;
    return Color(parsed);
  }

  static List<Object> colorExpression() => [
    'coalesce',
    ['get', 'route_color'],
    defaultColorHex,
  ];

  static List<Object> scaledWidth(double width) => [
    '*',
    width,
    [
      'coalesce',
      ['get', RideGeoJsonCache.widthScaleProperty],
      1,
    ],
  ];
}
