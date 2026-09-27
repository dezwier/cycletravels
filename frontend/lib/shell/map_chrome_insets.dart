import 'package:flutter/material.dart';

/// Spacing reserved for floating map chrome so map overlays clear it.
class MapChromeInsets {
  MapChromeInsets._();

  static const double topRowHeight = 84;
  static const double dismissRight = 12;
  static const double dismissTopGap = 8;

  static double dismissTop(BuildContext context) =>
      MediaQuery.paddingOf(context).top + dismissTopGap;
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

  /// Screen-fraction over which builder FABs and the scale bar fade to 0.
  static const double builderChromeFadeSpan = 0.06;

  /// 1 while the drawer is below the fade window, 0 at max size.
  static double builderChromeOpacity({
    required double sheetHeight,
    required double screenHeight,
    required double maxFraction,
  }) {
    if (sheetHeight <= 0 || screenHeight <= 0) return 1;
    final fraction = sheetHeight / screenHeight;
    final fadeStart = maxFraction - builderChromeFadeSpan;
    if (fraction <= fadeStart) return 1;
    if (fraction >= maxFraction - 8 / screenHeight) return 0;
    return (1 - (fraction - fadeStart) / builderChromeFadeSpan).clamp(0.0, 1.0);
  }

  static bool hidesBuilderMapChrome({
    required double sheetHeight,
    required double screenHeight,
    required double maxFraction,
  }) {
    return builderChromeOpacity(
          sheetHeight: sheetHeight,
          screenHeight: screenHeight,
          maxFraction: maxFraction,
        ) <=
        0;
  }

  static int scaleBarArgb(int opaqueArgb, double opacity) {
    final alpha = (opacity.clamp(0.0, 1.0) * 255).round() & 0xff;
    return (alpha << 24) | (opaqueArgb & 0x00ffffff);
  }

  /// Gap between the scale bar and the top of the bottom bar.
  static const double scaleBarToHudGap = 16;

  /// Inset from the left screen edge.
  static const double scaleBarLeft = 20;

  static double get scaleBarBottom => bottomRowHeight + scaleBarToHudGap;
}
