import 'package:flutter/material.dart';

/// Spacing reserved for floating map chrome so map overlays clear it.
class MapChromeInsets {
  MapChromeInsets._();

  static const double topRowHeight = 84;
  static const double bottomIconSize = 32;
  static const double bottomIconGlyphSize = 22;
  static const double bottomRowHeight = 62;
  static const double fabChromeGap = 20;
  static const double bottomBarSidePad = 16;

  static double profileHudBottom(BuildContext context) =>
      MediaQuery.paddingOf(context).top + topRowHeight;

  static double bottom(BuildContext context) =>
      MediaQuery.paddingOf(context).bottom + bottomRowHeight;

  static double fabBottom(BuildContext context) =>
      bottom(context) + fabChromeGap;

  /// Gap between builder FABs and the drawer (or the home indicator).
  static const double builderChromeGap = 8;

  static double builderFabBottom(
    BuildContext context, {
    required double sheetHeight,
  }) {
    if (sheetHeight <= 0) {
      return MediaQuery.paddingOf(context).bottom + fabChromeGap;
    }
    return sheetHeight + builderChromeGap;
  }

  /// Mapbox already applies the home-indicator inset, so this is extra margin.
  static double builderScaleMargin({
    required double sheetHeight,
    required double paddingBottom,
  }) {
    if (sheetHeight <= 0) return scaleBarToHudGap;
    return (sheetHeight + scaleBarToHudGap - paddingBottom).clamp(
      scaleBarToHudGap,
      double.infinity,
    );
  }

  static bool hidesBuilderMapChrome({
    required double sheetHeight,
    required double screenHeight,
    required double maxFraction,
  }) {
    if (sheetHeight <= 0 || screenHeight <= 0) return false;
    return sheetHeight >= screenHeight * maxFraction - 8;
  }

  /// Gap between the scale bar and the top of the Travels/Routes/Guides HUD.
  static const double scaleBarToHudGap = 16;

  /// Inset from the left screen edge.
  static const double scaleBarLeft = 20;

  static double get scaleBarBottom => bottomRowHeight + scaleBarToHudGap;
}
