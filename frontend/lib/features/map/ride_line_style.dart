import 'package:flutter/material.dart';

import '../../core/themes/app_theme.dart';
import 'ride_geojson_cache.dart';

/// Shared ride polyline styling for the main map and story preview maps.
class RideLineStyle {
  RideLineStyle._();

  static const String defaultColorHex = '#5E8B73';
  static const Color defaultColor = AppTheme.darkGreen;
  static const Color borderColor = Color(0xFFF2F7F4);
  static const double lineWidth = 4.0;
  static const double selectedLineWidth = 8.0;
  static const double lineOpacity = 0.92;
  static const double dimmedLineOpacity = 0.4;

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
