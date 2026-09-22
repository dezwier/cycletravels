import 'package:flutter/material.dart';

import '../../theme/map_chrome_theme.dart';

/// Shared surface colors for the elevation line and the mix pie.
class SurfaceStyle {
  SurfaceStyle._();

  static const order = [
    'paved',
    'gravel',
    'dirt',
    'grass',
    'sand',
    'cobble',
    'unknown',
  ];

  static const _colors = {
    'paved': Color(0xFF4C6B8A),
    'gravel': Color(0xFFC4A574),
    'dirt': Color(0xFF8C5A3C),
    'grass': Color(0xFF6B8F71),
    'sand': Color(0xFFD4C07A),
    'cobble': Color(0xFF7A746C),
  };

  static Color color(String? surface) {
    return _colors[surface] ?? MapChromeTheme.leather;
  }

  static String label(String? surface) {
    switch (surface) {
      case 'paved':
        return 'Paved';
      case 'gravel':
        return 'Gravel';
      case 'dirt':
        return 'Dirt';
      case 'grass':
        return 'Grass';
      case 'sand':
        return 'Sand';
      case 'cobble':
        return 'Cobble';
      default:
        return 'Unknown';
    }
  }
}
