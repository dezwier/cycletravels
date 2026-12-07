import 'package:flutter/material.dart';

import '../core/themes/app_theme.dart';

/// Shared colors for floating map chrome (HUD, FABs, bottom bar).
abstract final class MapChromeTheme {
  static const Color accent = AppTheme.darkGreen;

  static const Color gold = Color(0xFFA8C9B8);
  static const Color goldBright = Color(0xFFC5DCCF);
  static const Color cream = Color(0xFFF2F7F4);
  static const Color creamCard = Color(0xFFF6FAF8);
  static const Color darkGlass = Color(0x8C000000); // ~0.55
  static const Color darkGlassSoft = Color(0x73000000); // ~0.45
  static const Color brownText = Color(0xFF2C4A3C);
  static const Color warmFab = accent;
  static const Color labelMuted = Color(0xFF6A8A7A);

  static const Color leather = Color(0xFF355348);
  static const Color leatherMid = Color(0xFF426657);
  static const Color leatherHighlight = Color(0xFF4E7A68);

  static const Color leatherSoft = Color(0xFF4A6E5C);
  static const Color leatherSoftMid = accent;
  static const Color leatherSoftHighlight = Color(0xFF6F9C84);

  static const Color brassLight = Color(0xFFB5D0C3);
  static const Color brassMid = Color(0xFF8FB3A2);
  static const Color brassDark = Color(0xFF4E7A68);
  static const Color brassRim = Color(0xFF8FB3A2);

  static Color get chromeBorder => brassRim.withValues(alpha: 0.7);
  static const double chromeBorderWidth = 1.0;

  static const Color dialFace = leatherSoftMid;
  static const Color dialFaceWarm = leatherSoftHighlight;
  static const Color dialFaceDeep = leatherSoft;
  static const Color dialFaceGrey = Color(0xFF4E6B5D);

  static const Color parchment = Color(0xFFEEF5F1);
  static const Color parchmentEdge = Color(0xFFC5D6CC);
  static const Color parchmentShadow = Color(0xFFE4EDE8);

  /// Mapbox Standard monochrome land at overview zoom (day / dusk).
  static const Color mapLand = Color(0xFFD2D6D0);
  static const Color mapLandPulse = Color(0xFFE3E6E1);
  static const Color mapLandDark = Color(0xFF2A3034);
  static const Color mapLandDarkPulse = Color(0xFF3C454A);

  static const Color imagePlaceholder = Color(0xFFD8D5D0);
  static const Color imagePlaceholderPulse = Color(0xFFE8E5E0);
  static const Color imagePlaceholderDark = Color(0xFF3A3A3A);
  static const Color imagePlaceholderDarkPulse = Color(0xFF4A4A4A);

  static Color mapLandFor(Brightness brightness) =>
      brightness == Brightness.dark ? mapLandDark : mapLand;

  static Color mapLandPulseFor(Brightness brightness) =>
      brightness == Brightness.dark ? mapLandDarkPulse : mapLandPulse;

  static Color imagePlaceholderFor(Brightness brightness) =>
      brightness == Brightness.dark ? imagePlaceholderDark : imagePlaceholder;

  static Color imagePlaceholderPulseFor(Brightness brightness) =>
      brightness == Brightness.dark
      ? imagePlaceholderDarkPulse
      : imagePlaceholderPulse;

  static const Color mutedGold = Color(0xFFC5D8CE);
  static const Color hudGold = Color(0xFFD4E4DA);

  /// No custom serif bundled; system default is used.
  static const String? serifFont = null;
}
