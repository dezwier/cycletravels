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

  /// Gap between the scale bar and the top of the Stories/Routes/Guides HUD.
  static const double scaleBarToHudGap = 16;

  /// Inset from the left screen edge.
  static const double scaleBarLeft = 20;

  static double get scaleBarBottom => bottomRowHeight + scaleBarToHudGap;
}
